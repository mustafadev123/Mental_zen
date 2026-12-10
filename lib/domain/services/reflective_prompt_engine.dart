import 'dart:math' as math;

import '../models/mood_check_in.dart';
import '../models/mood_scale.dart';
import '../models/reflective_prompt.dart';
import 'baseline_prompts.dart';
import 'crisis_safety.dart';
import 'mood_validator.dart';

/// Featured AI Logic (Section 5): a rule-based pattern heuristic that turns
/// mood scores and tags (never journal or note text) into one labelled
/// reflective question, explains its basis, and abstains when data is sparse.
/// It is not a trained model or a clinical tool.
class ReflectivePromptEngine {
  const ReflectivePromptEngine();

  static const int windowDays = 14;
  static const int minCheckIns = PromptDecision.requiredCheckIns;
  static const int minTagDays = 3;
  static const int minTrendCheckIns = 10;
  static const double minLift = 0.25;
  static const double highLift = 0.35;
  static const double minSlope = 0.10;

  /// Slopes at or above this (with ≥ 10 check-ins) are high confidence. The
  /// proposal defines confidence for tag patterns only; this is our
  /// documented choice for trends.
  static const double highSlope = 0.20;

  /// Boundary values such as Lift = 0.25 must qualify even though floating
  /// point gives 0.24999…
  static const double _epsilon = 1e-9;

  /// [history] may contain anything; invalid entries are skipped.
  /// [todayNote] is checked on the device against the crisis phrase list.
  PromptDecision decide(
    List<MoodCheckIn> history,
    DateTime today, {
    String? todayNote,
  }) {
    final day = DateTime(today.year, today.month, today.day);
    final (valid, skipped) = _validWindow(history, day);

    if (todayNote != null && CrisisSafety.containsCrisisPhrase(todayNote)) {
      return PromptDecision(
        prompts: const [],
        validCheckIns: valid.length,
        skippedCheckIns: skipped,
        abstainReason: AbstainReason.crisis,
      );
    }

    if (valid.length < minCheckIns) {
      final progress =
          '${valid.length} of $minCheckIns check-ins in the last '
          '$windowDays days';
      final skippedNote = skipped == 0
          ? ''
          : ' $skipped ${skipped == 1 ? 'check-in was' : 'check-ins were'} '
                'skipped as invalid.';
      return PromptDecision(
        prompts: BaselinePrompts.rotationFrom(
          day,
          basis:
              'A personal prompt needs $minCheckIns check-ins; you have '
              '$progress.$skippedNote',
        ),
        validCheckIns: valid.length,
        skippedCheckIns: skipped,
        abstainReason: AbstainReason.notEnoughCheckIns,
      );
    }

    final candidates = [..._tagCandidates(valid), ?_trendCandidate(valid)]
      ..sort(_compare);

    return PromptDecision(
      prompts: [
        for (final c in candidates) c.prompt,
        if (candidates.isEmpty) _steady(valid.length),
        ...BaselinePrompts.rotationFrom(day),
      ],
      validCheckIns: valid.length,
      skippedCheckIns: skipped,
    );
  }

  /// Valid check-ins in the window (today and the 13 days before), oldest
  /// first, and how many were skipped as invalid. Entries older than the
  /// window are ignored, not counted as invalid.
  (List<MoodCheckIn>, int) _validWindow(
    List<MoodCheckIn> history,
    DateTime today,
  ) {
    final first = DateTime(today.year, today.month, today.day - windowDays + 1);
    final byDay = <String, MoodCheckIn>{};
    var skipped = 0;
    for (final checkIn in history) {
      final date = MoodValidator.isDateId(checkIn.localDate)
          ? DateTime.parse(checkIn.localDate)
          : null;
      if (date == null || !MoodScale.isValid(checkIn.score)) {
        skipped++;
        continue;
      }
      if (date.isAfter(today)) {
        skipped++;
        continue;
      }
      if (date.isBefore(first)) continue;
      if (byDay.containsKey(checkIn.localDate)) skipped++;
      byDay[checkIn.localDate] = checkIn;
    }
    final valid = byDay.values.toList()
      ..sort((a, b) => a.localDate.compareTo(b.localDate));
    return (valid, skipped);
  }

  List<_Candidate> _tagCandidates(List<MoodCheckIn> valid) {
    final n = valid.length;
    final lowAll = valid.where((c) => c.score <= 2).length;
    final highAll = valid.where((c) => c.score >= 4).length;
    final tags = {for (final c in valid) ...c.tags};
    final candidates = <_Candidate>[];

    for (final tag in tags) {
      final tagged = valid.where((c) => c.tags.contains(tag)).toList();
      final count = tagged.length;
      if (count < minTagDays) continue;
      final lastUsed = tagged.last.localDate;

      for (final low in [true, false]) {
        final hits = tagged
            .where((c) => low ? c.score <= 2 : c.score >= 4)
            .length;
        final overall = low ? lowAll : highAll;
        final lift = hits / count - overall / n;
        final confidence = tagConfidence(count, lift);
        if (confidence == null) continue;
        final score = lift * math.min(count / 5, 1);
        final pattern = low ? PromptPattern.lowTag : PromptPattern.highTag;
        candidates.add(
          _Candidate(
            score: score,
            lastUsed: lastUsed,
            tag: tag,
            prompt: ReflectivePrompt(
              key: '${pattern.id}-$tag',
              question: low
                  ? 'Days tagged "$tag" were more often low days for you. '
                        'What tends to happen on those days, and what might '
                        'make them a little easier?'
                  : 'Days tagged "$tag" were more often good days for you. '
                        'What about them seems to help, and how could you '
                        'make a little more room for that?',
              basis: low
                  ? 'Low mood on $hits of $count days tagged $tag, vs. '
                        '$overall of $n overall.'
                  : 'Good or great mood on $hits of $count days tagged '
                        '$tag, vs. $overall of $n overall.',
              pattern: pattern,
              source: PromptSource.pattern,
              confidence: confidence,
              tag: tag,
              score: score,
              sampleSize: count,
            ),
          ),
        );
      }
    }
    return candidates;
  }

  /// High if count ≥ 5 and Lift ≥ 0.35; medium if count ≥ 3 and Lift ≥ 0.25;
  /// otherwise low, which means abstain (null).
  static PromptConfidence? tagConfidence(int count, double lift) {
    if (count >= 5 && lift >= highLift - _epsilon) return PromptConfidence.high;
    if (count >= minTagDays && lift >= minLift - _epsilon) {
      return PromptConfidence.medium;
    }
    return null;
  }

  _Candidate? _trendCandidate(List<MoodCheckIn> valid) {
    if (valid.length < minTrendCheckIns) return null;
    final slope = leastSquaresSlope(valid);
    if (slope.abs() < minSlope - _epsilon) return null;
    final down = slope < 0;
    final score = math.min(slope.abs(), 0.5);
    final pattern = down ? PromptPattern.trendDown : PromptPattern.trendUp;
    return _Candidate(
      score: score,
      lastUsed: valid.last.localDate,
      tag: '',
      prompt: ReflectivePrompt(
        key: pattern.id,
        question: down
            ? 'Your check-ins have been drifting lower over the last two '
                  'weeks. What has been taking the most energy lately, and '
                  'what support might help?'
            : 'Your check-ins have been drifting higher over the last two '
                  'weeks. What do you think has been helping?',
        basis:
            'Mood went ${down ? 'down' : 'up'} by about '
            '${slope.abs().toStringAsFixed(2)} points a day across '
            '${valid.length} check-ins in the last $windowDays days.',
        pattern: pattern,
        source: PromptSource.pattern,
        confidence: slope.abs() >= highSlope - _epsilon
            ? PromptConfidence.high
            : PromptConfidence.medium,
        score: score,
        sampleSize: valid.length,
      ),
    );
  }

  ReflectivePrompt _steady(int n) => ReflectivePrompt(
    key: PromptPattern.steady.id,
    question:
        'Your moods have been fairly steady over the last two weeks. What is '
        'one small thing that has helped you keep going?',
    basis:
        'No clear pattern in your $n check-ins over the last $windowDays '
        'days.',
    pattern: PromptPattern.steady,
    source: PromptSource.pattern,
    sampleSize: n,
  );

  /// Highest score first; ties go to the most recently used tag, then
  /// alphabetical order.
  static int _compare(_Candidate a, _Candidate b) {
    if ((a.score - b.score).abs() > _epsilon) return b.score.compareTo(a.score);
    final recent = b.lastUsed.compareTo(a.lastUsed);
    if (recent != 0) return recent;
    return a.tag.compareTo(b.tag);
  }

  /// Least-squares slope of mood per calendar day (x = days since the first
  /// check-in, so missing days are gaps, not zeros).
  static double leastSquaresSlope(List<MoodCheckIn> checkIns) {
    if (checkIns.length < 2) return 0;
    final base = DateTime.parse(checkIns.first.localDate);
    final xs = [
      for (final c in checkIns)
        // Calendar days, immune to DST: compare UTC dates.
        DateTime.utc(
          DateTime.parse(c.localDate).year,
          DateTime.parse(c.localDate).month,
          DateTime.parse(c.localDate).day,
        ).difference(DateTime.utc(base.year, base.month, base.day)).inDays,
    ];
    final ys = [for (final c in checkIns) c.score];
    final n = checkIns.length;
    final meanX = xs.reduce((a, b) => a + b) / n;
    final meanY = ys.reduce((a, b) => a + b) / n;
    var covariance = 0.0;
    var variance = 0.0;
    for (var i = 0; i < n; i++) {
      covariance += (xs[i] - meanX) * (ys[i] - meanY);
      variance += (xs[i] - meanX) * (xs[i] - meanX);
    }
    return variance == 0 ? 0 : covariance / variance;
  }
}

class _Candidate {
  const _Candidate({
    required this.score,
    required this.lastUsed,
    required this.tag,
    required this.prompt,
  });

  final double score;
  final String lastUsed;
  final String tag;
  final ReflectivePrompt prompt;
}

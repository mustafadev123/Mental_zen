import '../models/mood_check_in.dart';
import '../models/reflective_prompt.dart';

class ReflectivePromptEngine {
  const ReflectivePromptEngine();

  ReflectivePrompt analyze(List<MoodCheckIn> history, DateTime today) {
    final start = DateUtilsOnly.subtractDays(today, 13);
    final valid = <String, MoodCheckIn>{};
    for (final item in history) {
      if (item.score < 1 || item.score > 5) continue;
      final date = DateTime.tryParse(item.localDate);
      if (date == null) continue;
      final local = DateTime(date.year, date.month, date.day);
      if (local.isBefore(start) || local.isAfter(today)) continue;
      valid[item.localDate] = item;
    }

    final entries = valid.values.toList()
      ..sort((a, b) => a.localDate.compareTo(b.localDate));

    if (entries.length < 7) {
      return ReflectivePrompt(
        question: 'What would make today feel a little more manageable?',
        pattern: PromptPattern.steady,
        confidence: PromptConfidence.low,
        basis:
            'Insufficient data: ${entries.length} of 7 check-ins in the 14-day window.',
        source: 'Rule-based prompt engine',
      );
    }

    final candidates = <_Candidate>[];
    final allTags = entries.expand((entry) => entry.tags).toSet();
    final lowAll =
        entries.where((entry) => entry.score <= 2).length / entries.length;
    final highAll =
        entries.where((entry) => entry.score >= 4).length / entries.length;

    for (final tag in allTags) {
      final tagged = entries
          .where((entry) => entry.tags.contains(tag))
          .toList();
      if (tagged.isEmpty) continue;
      final lowTagged = tagged.where((entry) => entry.score <= 2).length;
      final lowLift = (lowTagged / tagged.length) - lowAll;
      if (lowTagged >= 3 && lowLift >= 0.25) {
        candidates.add(
          _Candidate(
            score: lowLift * (tagged.length / 5).clamp(0, 1),
            pattern: PromptPattern.lowMoodTag,
            tag: tag,
            mostRecentTag: tagged.last.localDate,
            count: tagged.length,
            lift: lowLift,
            lowCount: lowTagged,
            overallCount: entries.where((entry) => entry.score <= 2).length,
            overallDays: entries.length,
          ),
        );
      }

      final highTagged = tagged.where((entry) => entry.score >= 4).length;
      final highLift = (highTagged / tagged.length) - highAll;
      if (highTagged >= 3 && highLift >= 0.25) {
        candidates.add(
          _Candidate(
            score: highLift * (tagged.length / 5).clamp(0, 1),
            pattern: PromptPattern.positiveMoodTag,
            tag: tag,
            mostRecentTag: tagged.last.localDate,
            count: tagged.length,
            lift: highLift,
            lowCount: highTagged,
            overallCount: entries.where((entry) => entry.score >= 4).length,
            overallDays: entries.length,
          ),
        );
      }
    }

    if (entries.length >= 10) {
      final slope = _leastSquaresSlope(entries);
      if (slope.abs() >= 0.10) {
        candidates.add(
          _Candidate(
            score: slope.abs().clamp(0, 0.5),
            pattern: PromptPattern.trend,
            count: entries.length,
            lift: slope.abs(),
          ),
        );
      }
    }

    if (candidates.isEmpty) {
      return ReflectivePrompt(
        question: 'What feels steady in your life this week?',
        pattern: PromptPattern.steady,
        confidence: PromptConfidence.low,
        basis: 'No eligible pattern across ${entries.length} valid check-ins.',
        source: 'Rule-based prompt engine',
      );
    }

    candidates.sort((a, b) {
      final score = b.score.compareTo(a.score);
      if (score != 0) return score;
      if (a.tag != null && b.tag != null) {
        final recent = b.mostRecentTag.compareTo(a.mostRecentTag);
        if (recent != 0) return recent;
        return a.tag!.compareTo(b.tag!);
      }
      return a.pattern.index.compareTo(b.pattern.index);
    });
    final winner = candidates.first;

    if (winner.pattern == PromptPattern.trend) {
      return ReflectivePrompt(
        question: 'What changes have you noticed alongside this mood trend?',
        pattern: PromptPattern.trend,
        confidence: PromptConfidence.medium,
        basis:
            'Trend across ${winner.count} valid check-ins; absolute least-squares slope ${winner.lift.toStringAsFixed(2)}.',
        source: 'Rule-based prompt engine',
      );
    }

    final confidence = winner.count >= 5 && winner.lift >= 0.35
        ? PromptConfidence.high
        : winner.count >= 3 && winner.lift >= 0.25
        ? PromptConfidence.medium
        : PromptConfidence.low;
    final low = winner.pattern == PromptPattern.lowMoodTag;
    final tag = winner.tag!;
    final count = low ? winner.lowCount : winner.lowCount;
    final label = low ? 'Low' : 'High';
    return ReflectivePrompt(
      question: low
          ? 'What support might help when $tag shows up in a difficult day?'
          : 'What is helping you make room for $tag on good days?',
      pattern: winner.pattern,
      confidence: confidence,
      basis:
          '$label mood on $count of ${winner.count} days tagged $tag, compared with ${winner.overallCount} of ${winner.overallDays} days overall.',
      source: 'Rule-based prompt engine',
    );
  }

  double _leastSquaresSlope(List<MoodCheckIn> entries) {
    if (entries.length < 2) return 0;
    final base = DateTime.parse(entries.first.localDate);
    var sumX = 0.0;
    var sumY = 0.0;
    var sumXY = 0.0;
    var sumXX = 0.0;
    for (final entry in entries) {
      final date = DateTime.parse(entry.localDate);
      final x = date.difference(base).inDays.toDouble();
      final y = entry.score.toDouble();
      sumX += x;
      sumY += y;
      sumXY += x * y;
      sumXX += x * x;
    }
    final count = entries.length.toDouble();
    final denominator = count * sumXX - sumX * sumX;
    if (denominator == 0) return 0;
    return (count * sumXY - sumX * sumY) / denominator;
  }
}

class _Candidate {
  _Candidate({
    required this.score,
    required this.pattern,
    this.tag,
    this.count = 0,
    this.lift = 0,
    this.lowCount = 0,
    this.overallCount = 0,
    this.overallDays = 0,
    this.mostRecentTag = '',
  });

  final double score;
  final PromptPattern pattern;
  final String? tag;
  final int count;
  final double lift;
  final int lowCount;
  final int overallCount;
  final int overallDays;
  final String mostRecentTag;
}

abstract final class DateUtilsOnly {
  static DateTime subtractDays(DateTime date, int days) {
    final local = DateTime(date.year, date.month, date.day);
    return local.subtract(Duration(days: days));
  }
}

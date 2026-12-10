import 'dart:math' as math;

import '../../models/reflective_prompt.dart';
import '../../models/wellness_insight.dart';
import '../crisis_safety.dart';
import '../prompt_safety_filter.dart';
import 'coping_strategies.dart';
import 'vader.dart';

/// Analyzer A (Master's feature): rule-based, entirely on the device.
///
/// Each entry gets a VADER tone score (-1 to +1). Three kinds of candidate
/// cards are scored:
///  - trigger: a tag whose entries read more negative (or positive) than
///    the rest;
///  - pattern: a weekday whose entries differ from the other days;
///  - correlation: two tags that often appear together, with a tone gap.
/// score = |tone gap| x min(sample / full, 1). Cards below [minScore] are
/// dropped (abstention). The default [minScore] was tuned on the dev split
/// of tool/evaluate_wellness.dart (see evaluation/wellness/report.md):
/// lower values let chance tone gaps through as cards. Up to 3 cards, at
/// most 2 of one kind.
class WellnessAnalyzer {
  WellnessAnalyzer(
    this.vader, {
    this.minEntries = 6,
    this.minScore = 0.425,
    this.minGap = 0.2,
    this.windowDays = 30,
    this.crisisDays = 14,
  });

  final Vader vader;
  final int minEntries;
  final double minScore;
  final double minGap;
  final int windowDays;

  /// Crisis language this recent stops all cards.
  final int crisisDays;

  static const int maxCards = 3;
  static const int minGroup = 3;

  static const _weekdays = [
    'Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', //
    'Sunday',
  ];

  static String _dateId(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-'
      '${d.month.toString().padLeft(2, '0')}-'
      '${d.day.toString().padLeft(2, '0')}';

  /// Entries in the window, crisis entries removed; also whether a recent
  /// one mentions crisis. Analyzer B uses the same selection.
  ({List<WellnessEntry> entries, bool crisis}) select(
    List<WellnessEntry> all,
    DateTime now,
  ) {
    final today = DateTime(now.year, now.month, now.day);
    final from = _dateId(today.subtract(Duration(days: windowDays - 1)));
    final crisisFrom = _dateId(today.subtract(Duration(days: crisisDays - 1)));
    final todayId = _dateId(today);
    var crisis = false;
    final kept = <WellnessEntry>[];
    for (final entry in all) {
      if (entry.localDate.compareTo(from) < 0 ||
          entry.localDate.compareTo(todayId) > 0 ||
          entry.text.trim().isEmpty) {
        continue;
      }
      if (CrisisSafety.containsCrisisPhrase(entry.text)) {
        if (entry.localDate.compareTo(crisisFrom) >= 0) crisis = true;
        continue;
      }
      kept.add(entry);
    }
    return (entries: kept, crisis: crisis);
  }

  WellnessAnalysis analyze(List<WellnessEntry> all, DateTime now) {
    final selection = select(all, now);
    if (selection.crisis) return const WellnessCrisis();
    final entries = selection.entries;
    if (entries.length < minEntries) {
      return WellnessAbstain(
        WellnessAbstainReason.notEnoughEntries,
        have: entries.length,
        need: minEntries,
      );
    }

    final tones = [for (final e in entries) vader.paragraphCompound(e.text)];
    final candidates =
        <WellnessCard>[
          ..._tagCards(entries, tones),
          ..._weekdayCards(entries, tones),
          ..._pairCards(entries, tones),
        ].where((c) => c.score + 1e-9 >= minScore).toList()..sort((a, b) {
          final byScore = b.score.compareTo(a.score);
          return byScore != 0 ? byScore : a.key.compareTo(b.key);
        });

    final chosen = <WellnessCard>[];
    for (final card in candidates) {
      if (chosen.length == maxCards) break;
      if (chosen.where((c) => c.kind == card.kind).length >= 2) continue;
      if (PromptSafetyFilter.statementViolation(card.text) != null) continue;
      chosen.add(card);
    }
    if (chosen.isEmpty) {
      return WellnessAbstain(
        WellnessAbstainReason.noClearPattern,
        have: entries.length,
        need: minEntries,
      );
    }
    return WellnessCards(chosen, entriesAnalyzed: entries.length);
  }

  /// Confidence from the score (the same thresholds for every kind). Every
  /// card shown already clears [minScore].
  static PromptConfidence confidenceFor(double score) => score >= 0.6
      ? PromptConfidence.high
      : score >= 0.5
      ? PromptConfidence.medium
      : PromptConfidence.low;

  static String _tone(double value) =>
      '${value >= 0 ? '+' : '−'}${value.abs().toStringAsFixed(2)}';

  static double _mean(Iterable<double> values) {
    var sum = 0.0;
    var n = 0;
    for (final v in values) {
      sum += v;
      n++;
    }
    return n == 0 ? 0 : sum / n;
  }

  /// Mean tone of [inGroup] entries vs the rest, or null if either side is
  /// too small or the gap is below [minGap].
  ({double inside, double outside, double gap, int n})? _gap(
    List<double> tones,
    bool Function(int i) inGroup,
  ) {
    final inside = <double>[];
    final outside = <double>[];
    for (var i = 0; i < tones.length; i++) {
      (inGroup(i) ? inside : outside).add(tones[i]);
    }
    if (inside.length < minGroup || outside.length < 2) return null;
    final a = _mean(inside);
    final b = _mean(outside);
    if ((a - b).abs() + 1e-9 < minGap) return null;
    return (inside: a, outside: b, gap: a - b, n: inside.length);
  }

  WellnessCard _card({
    required String key,
    required WellnessKind kind,
    required String text,
    required String basis,
    required int n,
    required double score,
    required Iterable<String> themes,
    required bool negative,
  }) {
    final (resource, coping) = CopingStrategies.forThemes(
      themes,
      negative: negative,
    );
    return WellnessCard(
      key: key,
      kind: kind,
      text: text,
      basis: basis,
      sampleSize: n,
      confidence: confidenceFor(score),
      source: WellnessSource.onDevice,
      copingResourceId: resource,
      copingText: coping,
      score: score,
    );
  }

  Iterable<WellnessCard> _tagCards(
    List<WellnessEntry> entries,
    List<double> tones,
  ) sync* {
    final tags = {for (final e in entries) ...e.tags};
    for (final tag in tags) {
      final gap = _gap(tones, (i) => entries[i].tags.contains(tag));
      if (gap == null) continue;
      final negative = gap.gap < 0;
      yield _card(
        key: 'trigger_$tag',
        kind: WellnessKind.trigger,
        text: negative
            ? 'Entries tagged "$tag" tend to read more negative than your '
                  'other entries.'
            : 'Entries tagged "$tag" tend to read more positive than your '
                  'other entries.',
        basis:
            'Average tone ${_tone(gap.inside)} across ${gap.n} entries '
            'tagged "$tag", vs ${_tone(gap.outside)} across '
            '${entries.length - gap.n} others (scale −1 to +1).',
        n: gap.n,
        score: gap.gap.abs() * math.min(gap.n / 6, 1),
        themes: [tag],
        negative: negative,
      );
    }
  }

  Iterable<WellnessCard> _weekdayCards(
    List<WellnessEntry> entries,
    List<double> tones,
  ) sync* {
    final weekdays = [
      for (final e in entries) DateTime.parse(e.localDate).weekday,
    ];
    for (var day = 1; day <= 7; day++) {
      final gap = _gap(tones, (i) => weekdays[i] == day);
      if (gap == null) continue;
      final name = _weekdays[day - 1];
      final negative = gap.gap < 0;
      yield _card(
        key: 'pattern_${name.toLowerCase()}',
        kind: WellnessKind.pattern,
        text:
            'Your $name entries tend to read more '
            '${negative ? 'negative' : 'positive'} than other days.',
        basis:
            'Average tone ${_tone(gap.inside)} across ${gap.n} $name '
            'entries, vs ${_tone(gap.outside)} on other days '
            '(scale −1 to +1).',
        n: gap.n,
        // Weekday effects are weaker evidence than a named tag.
        score: gap.gap.abs() * math.min(gap.n / 5, 1) * 0.9,
        themes: [
          for (var i = 0; i < entries.length; i++)
            if (weekdays[i] == day) ...entries[i].tags,
        ],
        negative: negative,
      );
    }
  }

  Iterable<WellnessCard> _pairCards(
    List<WellnessEntry> entries,
    List<double> tones,
  ) sync* {
    final counts = <String, int>{};
    for (final e in entries) {
      for (final tag in e.tags.toSet()) {
        counts[tag] = (counts[tag] ?? 0) + 1;
      }
    }
    final tags = counts.keys.where((t) => counts[t]! >= minGroup).toList()
      ..sort();
    for (var x = 0; x < tags.length; x++) {
      for (var y = x + 1; y < tags.length; y++) {
        final a = tags[x];
        final b = tags[y];
        bool both(int i) =>
            entries[i].tags.contains(a) && entries[i].tags.contains(b);
        final together = [
          for (var i = 0; i < entries.length; i++)
            if (both(i)) i,
        ].length;
        final smaller = math.min(counts[a]!, counts[b]!);
        final overlap = together / smaller;
        if (together < minGroup || overlap < 0.6) continue;
        final gap = _gap(tones, both);
        if (gap == null) continue;
        final negative = gap.gap < 0;
        yield _card(
          key: 'correlation_${a}_$b',
          kind: WellnessKind.correlation,
          text:
              '"$a" and "$b" often show up together, and those entries '
              'read more ${negative ? 'negative' : 'positive'}.',
          basis:
              'Together in $together of $smaller entries with the less '
              'common tag; average tone ${_tone(gap.inside)} vs '
              '${_tone(gap.outside)} for the rest (scale −1 to +1).',
          n: together,
          score: gap.gap.abs() * math.min(together / 5, 1) * overlap,
          themes: [a, b],
          negative: negative,
        );
      }
    }
  }
}

import '../models/mood_check_in.dart';
import '../models/mood_scale.dart';
import 'mood_validator.dart';

/// Insights windows (Section 6, Screen 5): the last 7 or 30 local days.
enum TrendRange {
  week(7, 'Week'),
  month(30, 'Month');

  const TrendRange(this.days, this.label);

  final int days;
  final String label;
}

/// One calendar day in the window; [score] is null when there was no
/// check-in, so the chart shows a gap, never a zero.
class DayMood {
  const DayMood({required this.day, required this.score});

  final DateTime day;
  final int? score;

  String get localDate => MoodValidator.dateId(day);
}

/// Average mood on days with one tag, compared with the window average.
class TagMood {
  const TagMood({
    required this.tag,
    required this.days,
    required this.average,
    required this.difference,
  });

  final String tag;

  /// Sample size: days in the window with this tag.
  final int days;
  final double average;

  /// [average] minus the window's overall average.
  final double difference;

  /// Fewer than 3 days is too few to compare (same floor as the prompt
  /// engine's tag patterns).
  bool get smallSample => days < MoodTrends.minTagDays;
}

class MoodTrend {
  const MoodTrend({
    required this.range,
    required this.days,
    required this.byTag,
    required this.skipped,
  });

  final TrendRange range;

  /// Every day of the window, oldest first.
  final List<DayMood> days;
  final List<TagMood> byTag;

  /// Invalid check-ins left out (out-of-range score, bad or future date).
  final int skipped;

  int get checkIns => days.where((d) => d.score != null).length;
  int get missingDays => days.length - checkIns;

  /// A trend is shown only with at least 7 check-ins in the window.
  bool get sufficient => checkIns >= MoodTrends.minCheckIns;

  /// "5 of 7".
  String get progress =>
      '${checkIns.clamp(0, MoodTrends.minCheckIns)} of '
      '${MoodTrends.minCheckIns}';

  double? get average {
    final scores = [
      for (final d in days)
        if (d.score != null) d.score!,
    ];
    if (scores.isEmpty) return null;
    return scores.reduce((a, b) => a + b) / scores.length;
  }
}

abstract final class MoodTrends {
  static const int minCheckIns = 7;
  static const int minTagDays = 3;

  static MoodTrend compute(
    Iterable<MoodCheckIn> checkIns,
    DateTime today,
    TrendRange range,
  ) {
    final end = DateTime(today.year, today.month, today.day);
    final start = DateTime(end.year, end.month, end.day - range.days + 1);
    final byDay = <String, MoodCheckIn>{};
    var skipped = 0;
    for (final c in checkIns) {
      if (!MoodValidator.isDateId(c.localDate) || !MoodScale.isValid(c.score)) {
        skipped++;
        continue;
      }
      final day = DateTime.parse(c.localDate);
      if (day.isAfter(end)) {
        skipped++;
        continue;
      }
      if (day.isBefore(start)) continue;
      byDay[c.localDate] = c;
    }

    final days = [
      for (var i = 0; i < range.days; i++)
        () {
          final day = DateTime(start.year, start.month, start.day + i);
          return DayMood(
            day: day,
            score: byDay[MoodValidator.dateId(day)]?.score,
          );
        }(),
    ];

    final valid = byDay.values.toList();
    final overall = valid.isEmpty
        ? 0.0
        : valid.map((c) => c.score).reduce((a, b) => a + b) / valid.length;
    final tags = {for (final c in valid) ...c.tags};
    final byTag =
        [
          for (final tag in tags)
            () {
              final tagged = valid.where((c) => c.tags.contains(tag)).toList();
              final average =
                  tagged.map((c) => c.score).reduce((a, b) => a + b) /
                  tagged.length;
              return TagMood(
                tag: tag,
                days: tagged.length,
                average: average,
                difference: average - overall,
              );
            }(),
        ]..sort((a, b) {
          final byCount = b.days.compareTo(a.days);
          return byCount != 0 ? byCount : a.tag.compareTo(b.tag);
        });

    return MoodTrend(range: range, days: days, byTag: byTag, skipped: skipped);
  }
}

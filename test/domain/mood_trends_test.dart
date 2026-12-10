import 'package:flutter_test/flutter_test.dart';
import 'package:mental_zen/domain/models/mood_check_in.dart';
import 'package:mental_zen/domain/services/mood_trends.dart';
import 'package:mental_zen/domain/services/mood_validator.dart';

final today = DateTime(2026, 12, 9, 21);

MoodCheckIn day(int daysAgo, int score, [List<String> tags = const []]) {
  final date = DateTime(today.year, today.month, today.day - daysAgo);
  return MoodCheckIn(
    score: score,
    localDate: MoodValidator.dateId(date),
    utcTimestamp: date.toUtc(),
    timezone: 'America/New_York',
    tags: tags,
  );
}

void main() {
  test('missing days are gaps (null), never zeros', () {
    final trend = MoodTrends.compute(
      [day(0, 4), day(2, 2), day(6, 3)],
      today,
      TrendRange.week,
    );
    expect(trend.days, hasLength(7));
    expect(trend.days.first.localDate, '2026-12-03');
    expect(trend.days.last.localDate, '2026-12-09');
    expect(trend.days.map((d) => d.score), [3, null, null, null, 2, null, 4]);
    expect(trend.checkIns, 3);
    expect(trend.missingDays, 4);
    expect(trend.average, closeTo(3, 1e-9), reason: 'gaps do not count');
  });

  test('a trend needs 7 check-ins in the window', () {
    final six = [for (var i = 0; i < 6; i++) day(i, 3)];
    final week = MoodTrends.compute(six, today, TrendRange.week);
    expect(week.sufficient, isFalse);
    expect(week.progress, '6 of 7');

    final seven = MoodTrends.compute(
      [...six, day(6, 3)],
      today,
      TrendRange.week,
    );
    expect(seven.sufficient, isTrue);
  });

  test('the window edge: day 6 is in the week, day 7 is not', () {
    final trend = MoodTrends.compute(
      [day(6, 5), day(7, 1)],
      today,
      TrendRange.week,
    );
    expect(trend.checkIns, 1);
    expect(trend.days.first.score, 5);

    final month = MoodTrends.compute(
      [day(29, 5), day(30, 1)],
      today,
      TrendRange.month,
    );
    expect(month.days, hasLength(30));
    expect(month.checkIns, 1);
  });

  test('invalid and future check-ins are skipped', () {
    final trend = MoodTrends.compute(
      [day(0, 3), day(1, 0), day(2, 6), day(-1, 4)],
      today,
      TrendRange.week,
    );
    expect(trend.checkIns, 1);
    expect(trend.skipped, 3);
  });

  test('mood by tag: averages, sample sizes and small samples', () {
    final trend = MoodTrends.compute(
      [
        day(0, 2, ['exams']),
        day(1, 1, ['exams', 'sleep']),
        day(2, 2, ['exams']),
        day(3, 4, ['friends']),
        day(4, 5, ['friends']),
        day(5, 4),
        day(6, 3),
      ],
      today,
      TrendRange.week,
    );
    final exams = trend.byTag.firstWhere((t) => t.tag == 'exams');
    expect(exams.days, 3);
    expect(exams.average, closeTo(5 / 3, 1e-9));
    expect(exams.difference, closeTo(5 / 3 - 3, 1e-9));
    expect(exams.smallSample, isFalse);

    final friends = trend.byTag.firstWhere((t) => t.tag == 'friends');
    expect(friends.days, 2);
    expect(friends.smallSample, isTrue);

    expect(trend.byTag.map((t) => t.tag), [
      'exams',
      'friends',
      'sleep',
    ], reason: 'most days first, then alphabetical');
  });

  test('month ending across a DST change still has 30 calendar days', () {
    final trend = MoodTrends.compute(
      const [],
      DateTime(2026, 11, 20),
      TrendRange.month,
    );
    expect(trend.days.first.localDate, '2026-10-22');
    expect(trend.days.last.localDate, '2026-11-20');
    expect(trend.days.map((d) => d.localDate).toSet(), hasLength(30));
  });
}

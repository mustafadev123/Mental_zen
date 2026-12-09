import 'package:flutter_test/flutter_test.dart';
import 'package:mental_zen/domain/models/mood_check_in.dart';
import 'package:mental_zen/domain/services/mood_validator.dart';

void main() {
  MoodCheckIn validCheckIn() => MoodCheckIn(
    score: 4,
    localDate: '2026-12-09',
    utcTimestamp: DateTime.utc(2026, 12, 9),
    timezone: 'America/Chicago',
  );

  test('accepts a valid mood check-in', () {
    expect(MoodValidator.validate(validCheckIn()), isNull);
  });

  test('rejects scores outside one to five', () {
    final checkIn = MoodCheckIn(
      score: 6,
      localDate: '2026-12-09',
      utcTimestamp: DateTime.utc(2026, 12, 9),
      timezone: 'UTC',
    );
    expect(MoodValidator.validate(checkIn), contains('1 and 5'));
  });

  test('rejects more than five tags', () {
    final checkIn = MoodCheckIn(
      score: 3,
      localDate: '2026-12-09',
      utcTimestamp: DateTime.utc(2026, 12, 9),
      timezone: 'UTC',
      tags: const ['a', 'b', 'c', 'd', 'e', 'f'],
    );
    expect(MoodValidator.validate(checkIn), contains('five'));
  });

  test('formats local date IDs', () {
    expect(MoodValidator.dateId(DateTime(2026, 3, 9)), '2026-03-09');
  });

  test('rejects invalid date format', () {
    final checkIn = MoodCheckIn(
      score: 3,
      localDate: '2026/12/09',
      utcTimestamp: DateTime.utc(2026, 12, 9),
      timezone: 'UTC',
    );
    expect(MoodValidator.validate(checkIn), contains('yyyy-MM-dd'));
  });

  test('rejects notes over 280 characters', () {
    final checkIn = MoodCheckIn(
      score: 3,
      localDate: '2026-12-09',
      utcTimestamp: DateTime.utc(2026, 12, 9),
      timezone: 'UTC',
      note: List.filled(281, 'a').join(),
    );
    expect(MoodValidator.validate(checkIn), contains('280'));
  });

  test('allows exactly five tags', () {
    final checkIn = MoodCheckIn(
      score: 3,
      localDate: '2026-12-09',
      utcTimestamp: DateTime.utc(2026, 12, 9),
      timezone: 'UTC',
      tags: const ['a', 'b', 'c', 'd', 'e'],
    );
    expect(MoodValidator.validate(checkIn), isNull);
  });
}

import 'package:flutter_test/flutter_test.dart';
import 'package:mental_zen/domain/models/journal_entry.dart';
import 'package:mental_zen/domain/models/mood_check_in.dart';
import 'package:mental_zen/domain/services/journal_validator.dart';
import 'package:mental_zen/domain/services/mood_validator.dart';
import 'package:mental_zen/domain/services/tag_rules.dart';

void main() {
  final today = DateTime(2026, 12, 9, 21);

  group('JournalValidator', () {
    JournalDraft draft({
      String body = 'Today was calm.',
      String localDate = '2026-12-09',
      List<String> tags = const [],
      String? moodRef,
    }) => JournalDraft(
      body: body,
      localDate: localDate,
      tags: tags,
      moodRef: moodRef,
    );

    test('accepts a normal entry', () {
      expect(JournalValidator.validate(draft(), today: today), isNull);
    });

    test('rejects an empty body', () {
      expect(JournalValidator.validate(draft(body: '   ')), isNotNull);
    });

    test('allows exactly 10,000 characters and rejects 10,001', () {
      expect(JournalValidator.validate(draft(body: 'a' * 10000)), isNull);
      expect(JournalValidator.validate(draft(body: 'a' * 10001)), isNotNull);
    });

    test('rejects a future date', () {
      expect(
        JournalValidator.validate(draft(localDate: '2026-12-10'), today: today),
        contains('future'),
      );
    });

    test('moodRef must be the same day', () {
      expect(JournalValidator.validate(draft(moodRef: '2026-12-09')), isNull);
      expect(
        JournalValidator.validate(draft(moodRef: '2026-12-08')),
        isNotNull,
      );
    });
  });

  group('TagRules', () {
    test('0-5 tags of 1-20 characters, no duplicates', () {
      expect(TagRules.validate(const []), isNull);
      expect(TagRules.validate(['x' * 20]), isNull);
      expect(TagRules.validate(['x' * 21]), isNotNull);
      expect(TagRules.validate(const ['']), isNotNull);
      expect(TagRules.validate(const ['a', 'a']), isNotNull);
      expect(
        TagRules.validate(const ['a', 'b', 'c', 'd', 'e', 'f']),
        isNotNull,
      );
    });
  });

  group('MoodValidator', () {
    MoodCheckIn checkIn(String localDate) => MoodCheckIn(
      score: 3,
      localDate: localDate,
      utcTimestamp: DateTime.utc(2026, 12, 9),
      timezone: 'America/New_York',
    );

    test('rejects a future-dated check-in', () {
      expect(
        MoodValidator.validate(checkIn('2026-12-10'), today: today),
        contains('future'),
      );
      expect(
        MoodValidator.validate(checkIn('2026-12-09'), today: today),
        isNull,
      );
    });

    test('rejects impossible calendar dates', () {
      expect(MoodValidator.isDateId('2026-02-30'), isFalse);
      expect(MoodValidator.isDateId('2026-2-3'), isFalse);
      expect(MoodValidator.isDateId('2026-02-28'), isTrue);
    });

    test('a daylight-saving change never creates a second day', () {
      // US DST began 2026-03-08 at 02:00 local time.
      final beforeChange = DateTime(2026, 3, 8, 1, 30);
      final afterChange = DateTime(2026, 3, 8, 3, 30);
      expect(
        MoodValidator.dateId(beforeChange),
        MoodValidator.dateId(afterChange),
      );
    });
  });
}

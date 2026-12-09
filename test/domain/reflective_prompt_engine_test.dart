import 'package:flutter_test/flutter_test.dart';
import 'package:mental_zen/domain/models/mood_check_in.dart';
import 'package:mental_zen/domain/services/crisis_safety.dart';
import 'package:mental_zen/domain/services/reflective_prompt_engine.dart';

MoodCheckIn checkIn(int day, int score, [List<String> tags = const []]) {
  final date = DateTime(2026, 12, day);
  final id =
      '${date.year}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';
  return MoodCheckIn(
    score: score,
    localDate: id,
    utcTimestamp: date.toUtc(),
    timezone: 'UTC',
    tags: tags,
  );
}

void main() {
  test('abstains with insufficient data', () {
    final prompt = const ReflectivePromptEngine().analyze(
      List.generate(5, (index) => checkIn(index + 1, 3)),
      DateTime(2026, 12, 9),
    );
    expect(prompt.basis, contains('5 of 7'));
  });

  test('detects low-mood tag pattern', () {
    final history = [
      for (var day = 1; day <= 7; day++)
        checkIn(day, day <= 4 ? 2 : 4, ['exams']),
    ];
    final prompt = const ReflectivePromptEngine().analyze(
      history,
      DateTime(2026, 12, 9),
    );
    expect(prompt.question, isNot(contains('caused')));
  });

  test('local crisis safety check detects crisis language', () {
    expect(CrisisSafety.containsCrisisPhrase('I want to kill myself'), isTrue);
  });

  test('local crisis safety check does not overmatch ordinary text', () {
    expect(CrisisSafety.containsCrisisPhrase('I had a calm day'), isFalse);
  });
}

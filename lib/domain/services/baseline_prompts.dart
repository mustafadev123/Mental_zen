import '../models/reflective_prompt.dart';

/// The evaluation baseline (Section 9): a fixed rotation of 10 general
/// reflective questions, chosen by day of year mod 10. Also the labelled
/// "General prompt" fallback when the engine abstains.
abstract final class BaselinePrompts {
  static const List<String> questions = [
    'What is one thing that went better than you expected today?',
    'What has been on your mind most this week, and how are you carrying it?',
    'When did you feel most like yourself recently, and what were you doing?',
    'What is one small thing you could do tomorrow to be kind to yourself?',
    'Who or what gave you a bit of energy lately?',
    'What would make the rest of this week feel a little more manageable?',
    'What is something you look forward to, however small?',
    'What did you need today that you did not get, and how might you ask for it?',
    'What helped you get through a hard moment recently?',
    'If a friend had your day, what would you want to tell them?',
  ];

  /// 1 for January 1st.
  static int dayOfYear(DateTime day) =>
      DateTime.utc(
        day.year,
        day.month,
        day.day,
      ).difference(DateTime.utc(day.year)).inDays +
      1;

  static int indexFor(DateTime day) => dayOfYear(day) % questions.length;

  /// The baseline's single prompt for [day].
  static String questionFor(DateTime day) => questions[indexFor(day)];

  /// All ten, starting with [day]'s, as labelled general prompts.
  static List<ReflectivePrompt> rotationFrom(DateTime day, {String? basis}) {
    final start = indexFor(day);
    return [
      for (var i = 0; i < questions.length; i++)
        ReflectivePrompt(
          key: 'general-${(start + i) % questions.length}',
          question: questions[(start + i) % questions.length],
          basis: basis ?? 'A general reflective question.',
          pattern: PromptPattern.general,
          source: PromptSource.general,
        ),
    ];
  }
}

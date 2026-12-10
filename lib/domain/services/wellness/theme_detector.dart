/// Themes Wellness Insights can name, each with the words that signal it.
/// Shared by the coping-strategy mapping and the evaluation.
enum WellnessTheme {
  sleep(['sleep', 'tired', 'insomnia', 'bed', 'nap', 'rest', 'exhausted']),
  anxiety([
    'anxious', 'anxiety', 'panic', 'worry', 'worried', 'nervous', //
    'overwhelm', 'dread',
  ]),
  stress([
    'exam',
    'study',
    'school',
    'class',
    'work',
    'job',
    'deadline',
    'stress',
    'busy',
    'assignment',
    'project',
    'money',
    'boss',
    'shift',
  ]),
  social([
    'lonely',
    'alone',
    'friend',
    'family',
    'social',
    'relationship',
    'partner',
    'breakup',
    'roommate',
    'mom',
    'dad',
    'sister',
    'brother',
  ]);

  const WellnessTheme(this.keywords);

  final List<String> keywords;

  static WellnessTheme? fromId(String id) =>
      values.where((t) => t.name == id).firstOrNull;
}

abstract final class ThemeDetector {
  static final _word = RegExp(r"[a-z']+");

  /// The first theme any of [words] signals, in enum order.
  static WellnessTheme? firstIn(Iterable<String> words) {
    final lower = words.map((w) => w.toLowerCase()).toList();
    for (final theme in WellnessTheme.values) {
      if (lower.any((w) => theme.keywords.any(w.contains))) return theme;
    }
    return null;
  }

  /// Every theme an entry's text or tags signal (keyword prefixes, so
  /// "exams" and "studying" count).
  static Set<WellnessTheme> themesIn(
    String text, [
    List<String> tags = const [],
  ]) {
    final words = [
      ..._word.allMatches(text.toLowerCase()).map((m) => m[0]!),
      ...tags.map((t) => t.toLowerCase()),
    ];
    return {
      for (final theme in WellnessTheme.values)
        if (words.any((w) => theme.keywords.any(w.startsWith))) theme,
    };
  }
}

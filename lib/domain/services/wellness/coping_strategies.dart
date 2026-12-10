/// One coping strategy per theme, each linked to a resource id in the cited
/// catalog (assets/resources/resources.json).
abstract final class CopingStrategies {
  static const _themes = <(List<String>, String, String)>[
    (
      ['sleep', 'tired', 'insomnia', 'bed', 'nap', 'rest'],
      'nhlbi-sleep-habits',
      'A steady wind-down routine can make rest easier.',
    ),
    (
      [
        'anxious',
        'anxiety',
        'panic',
        'worry',
        'worried',
        'nervous',
        'overwhelm',
      ],
      'grounding-54321',
      'When it builds up, try the 5-4-3-2-1 grounding exercise.',
    ),
    (
      [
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
      ],
      'nimh-stress',
      'Small breaks and naming what is in your control can ease stress.',
    ),
    (
      [
        'lonely',
        'alone',
        'friend',
        'family',
        'social',
        'relationship',
        'partner',
        'breakup',
      ],
      'nimh-caring',
      'Reaching out to someone you trust, even briefly, can help.',
    ),
  ];

  static const String defaultResource = 'box-breathing';
  static const String defaultText =
      'A few minutes of box breathing can help you reset.';
  static const String positiveResource = 'nimh-caring';
  static const String positiveText =
      'Notice what helped here and make room for more of it.';

  /// Every resource id used here (tests check they exist).
  static Set<String> get resourceIds => {
    for (final (_, id, _) in _themes) id,
    defaultResource,
    positiveResource,
  };

  /// The strategy for [themes] (tags or theme words); positive observations
  /// get a "keep what helps" strategy.
  static (String resourceId, String text) forThemes(
    Iterable<String> themes, {
    required bool negative,
  }) {
    if (!negative) return (positiveResource, positiveText);
    final words = themes.map((t) => t.toLowerCase()).toList();
    for (final (keys, id, text) in _themes) {
      if (words.any((w) => keys.any(w.contains))) return (id, text);
    }
    return (defaultResource, defaultText);
  }
}

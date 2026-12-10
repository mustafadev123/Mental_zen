import 'theme_detector.dart';

/// One coping strategy per theme, each linked to a resource id in the cited
/// catalog (assets/resources/resources.json).
abstract final class CopingStrategies {
  static const Map<WellnessTheme, (String, String)> byTheme = {
    WellnessTheme.sleep: (
      'nhlbi-sleep-habits',
      'A steady wind-down routine can make rest easier.',
    ),
    WellnessTheme.anxiety: (
      'grounding-54321',
      'When it builds up, try the 5-4-3-2-1 grounding exercise.',
    ),
    WellnessTheme.stress: (
      'nimh-stress',
      'Small breaks and naming what is in your control can ease stress.',
    ),
    WellnessTheme.social: (
      'nimh-caring',
      'Reaching out to someone you trust, even briefly, can help.',
    ),
  };

  static const String defaultResource = 'box-breathing';
  static const String defaultText =
      'A few minutes of box breathing can help you reset.';
  static const String positiveResource = 'nimh-caring';
  static const String positiveText =
      'Notice what helped here and make room for more of it.';

  /// Every resource id used here (tests check they exist).
  static Set<String> get resourceIds => {
    for (final (id, _) in byTheme.values) id,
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
    final theme = ThemeDetector.firstIn(themes);
    return theme == null ? (defaultResource, defaultText) : byTheme[theme]!;
  }
}

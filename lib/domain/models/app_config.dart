/// Values Remote Config can change without an app update (thresholds and
/// the AI kill switch). The defaults are the evaluated, shipped values.
class AppConfig {
  const AppConfig({
    this.insightsModelEnabled = true,
    this.wellnessMinScore = 0.425,
    this.wellnessMinEntries = 6,
  });

  /// Kill switch for Analyzer B (the AI model). Analyzer A keeps working.
  final bool insightsModelEnabled;

  /// Analyzer A's abstention threshold (tuned in evaluation/wellness).
  final double wellnessMinScore;
  final int wellnessMinEntries;

  static const keyModelEnabled = 'insights_model_enabled';
  static const keyMinScore = 'wellness_min_score';
  static const keyMinEntries = 'wellness_min_entries';

  static const defaults = AppConfig();

  Map<String, Object> toDefaults() => {
    keyModelEnabled: insightsModelEnabled,
    keyMinScore: wellnessMinScore,
    keyMinEntries: wellnessMinEntries,
  };

  /// Out-of-range remote values fall back to the defaults, so a typo in the
  /// console cannot switch abstention off.
  factory AppConfig.fromValues({
    required bool modelEnabled,
    required double minScore,
    required int minEntries,
  }) => AppConfig(
    insightsModelEnabled: modelEnabled,
    wellnessMinScore: minScore >= 0.1 && minScore <= 1
        ? minScore
        : defaults.wellnessMinScore,
    wellnessMinEntries: minEntries >= 3 && minEntries <= 30
        ? minEntries
        : defaults.wellnessMinEntries,
  );
}

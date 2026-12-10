/// Per-feature AI consent. Reflective prompts default on (they use mood
/// scores and tags only); Wellness Insights default off and need opt-in.
/// The AI model (Analyzer B) needs its own opt-in on top, and the feature
/// can be paused without losing the choice.
class AiConsent {
  const AiConsent({
    this.prompts = true,
    this.insights = false,
    this.insightsModel = false,
    this.insightsPaused = false,
  });

  final bool prompts;
  final bool insights;

  /// Redacted journal text may be sent to the language model.
  final bool insightsModel;
  final bool insightsPaused;

  /// Wellness Insights should be computed and shown.
  bool get insightsActive => insights && !insightsPaused;

  /// Analyzer B may run.
  bool get modelActive => insightsActive && insightsModel;

  AiConsent copyWith({
    bool? prompts,
    bool? insights,
    bool? insightsModel,
    bool? insightsPaused,
  }) => AiConsent(
    prompts: prompts ?? this.prompts,
    insights: insights ?? this.insights,
    insightsModel: insightsModel ?? this.insightsModel,
    insightsPaused: insightsPaused ?? this.insightsPaused,
  );

  Map<String, Object?> toMap() => {
    'prompts': prompts,
    'insights': insights,
    'insightsModel': insightsModel,
    'insightsPaused': insightsPaused,
  };

  factory AiConsent.fromMap(Map<String, Object?>? map) => AiConsent(
    prompts: map?['prompts'] as bool? ?? true,
    insights: map?['insights'] as bool? ?? false,
    insightsModel: map?['insightsModel'] as bool? ?? false,
    insightsPaused: map?['insightsPaused'] as bool? ?? false,
  );
}

/// users/{uid} profile document (Section 8). Its existence marks that the
/// user has finished onboarding.
class UserProfile {
  const UserProfile({
    required this.uid,
    required this.timezone,
    required this.aiConsent,
    this.createdAt,
  });

  final String uid;
  final String timezone;
  final AiConsent aiConsent;
  final DateTime? createdAt;
}

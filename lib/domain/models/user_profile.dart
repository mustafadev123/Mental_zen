/// Per-feature AI consent. Reflective prompts default on (they use mood
/// scores and tags only); Wellness Insights default off and need opt-in.
class AiConsent {
  const AiConsent({this.prompts = true, this.insights = false});

  final bool prompts;
  final bool insights;

  AiConsent copyWith({bool? prompts, bool? insights}) => AiConsent(
    prompts: prompts ?? this.prompts,
    insights: insights ?? this.insights,
  );

  Map<String, Object?> toMap() => {'prompts': prompts, 'insights': insights};

  factory AiConsent.fromMap(Map<String, Object?>? map) => AiConsent(
    prompts: map?['prompts'] as bool? ?? true,
    insights: map?['insights'] as bool? ?? false,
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

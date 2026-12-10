/// What a prompt is based on. Stored as the Insight `type`.
enum PromptPattern {
  lowTag('low_tag'),
  highTag('high_tag'),
  trendDown('trend_down'),
  trendUp('trend_up'),
  steady('steady'),
  general('general');

  const PromptPattern(this.id);

  final String id;
}

enum PromptConfidence {
  low,
  medium,
  high;

  String get label => switch (this) {
    low => 'Low confidence',
    medium => 'Medium confidence',
    high => 'High confidence',
  };
}

/// Where the wording came from (Insight `source`): a pattern template, the
/// general rotation, or a language-model rephrasing.
enum PromptSource { pattern, general, llm }

enum PromptFeedback {
  helpful('helpful'),
  notHelpful('not_helpful');

  const PromptFeedback(this.id);

  final String id;

  static PromptFeedback? fromId(Object? id) =>
      values.where((f) => f.id == id).firstOrNull;
}

/// One reflective question with its explanation (Section 5).
class ReflectivePrompt {
  const ReflectivePrompt({
    required this.key,
    required this.question,
    required this.basis,
    required this.pattern,
    required this.source,
    this.confidence,
    this.tag,
    this.score,
    this.sampleSize,
  });

  /// Stable id for this prompt on a given day, e.g. `low_tag-exams`.
  final String key;

  /// A question (≤ 40 words) that asks rather than asserts.
  final String question;

  /// Plain-language basis, e.g. "Low mood on 4 of 5 days tagged exams,
  /// vs. 6 of 14 overall."
  final String basis;
  final PromptPattern pattern;
  final PromptSource source;

  /// Null for general and steady prompts, which are not pattern claims.
  final PromptConfidence? confidence;
  final String? tag;

  /// Selection score (Section 5), for patterns only.
  final double? score;

  /// Days (tag patterns) or check-ins (trend, steady) the prompt rests on.
  final int? sampleSize;

  bool get isPersonal =>
      pattern != PromptPattern.general && pattern != PromptPattern.steady;
}

/// Why the engine gave no personal prompt.
enum AbstainReason { notEnoughCheckIns, crisis, turnedOff }

/// The engine's output for one day.
class PromptDecision {
  const PromptDecision({
    required this.prompts,
    required this.validCheckIns,
    required this.skippedCheckIns,
    this.abstainReason,
  });

  /// Best first. "Another prompt" moves through this list. Empty only when
  /// a crisis phrase was found.
  final List<ReflectivePrompt> prompts;

  /// Valid check-ins in the 14-day window.
  final int validCheckIns;

  /// Out-of-range, future-dated or duplicate check-ins that were skipped.
  final int skippedCheckIns;
  final AbstainReason? abstainReason;

  static const int requiredCheckIns = 7;

  bool get isCrisis => abstainReason == AbstainReason.crisis;

  /// "5 of 7 check-ins".
  String get progress =>
      '${validCheckIns.clamp(0, requiredCheckIns)} of $requiredCheckIns '
      'check-ins';
}

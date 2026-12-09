enum PromptPattern { lowMoodTag, positiveMoodTag, trend, steady }

enum PromptConfidence { low, medium, high }

class ReflectivePrompt {
  const ReflectivePrompt({
    required this.question,
    required this.pattern,
    required this.confidence,
    required this.basis,
    required this.source,
  });

  final String question;
  final PromptPattern pattern;
  final PromptConfidence confidence;
  final String basis;
  final String source;
}

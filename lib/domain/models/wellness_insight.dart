import 'reflective_prompt.dart';

/// The three card types of the Master's feature.
enum WellnessKind {
  pattern('pattern', 'Pattern'),
  trigger('trigger', 'Possible trigger'),
  correlation('correlation', 'Correlation');

  const WellnessKind(this.id, this.label);

  final String id;
  final String label;

  static WellnessKind? fromId(Object? id) =>
      values.where((k) => k.id == id).firstOrNull;
}

/// Which analyzer produced a card.
enum WellnessSource {
  /// Analyzer A: rule-based, on the device.
  onDevice('On-device analysis'),

  /// Analyzer B: the language model, given redacted text.
  model('AI model');

  const WellnessSource(this.label);

  final String label;
}

/// A journal entry as the analyzers see it.
class WellnessEntry {
  const WellnessEntry({
    required this.localDate,
    required this.text,
    this.tags = const [],
  });

  final String localDate;
  final String text;
  final List<String> tags;
}

/// One insight card: a short observation, its basis and sample size, a
/// confidence label and one coping strategy linked to a cited resource.
class WellnessCard {
  const WellnessCard({
    required this.key,
    required this.kind,
    required this.text,
    required this.basis,
    required this.sampleSize,
    required this.confidence,
    required this.source,
    required this.copingResourceId,
    required this.copingText,
    this.score = 0,
  });

  final String key;
  final WellnessKind kind;
  final String text;
  final String basis;

  /// Entries the observation rests on.
  final int sampleSize;
  final PromptConfidence confidence;
  final WellnessSource source;

  /// Id of a resource in the cited catalog.
  final String copingResourceId;
  final String copingText;
  final double score;
}

enum WellnessAbstainReason { notEnoughEntries, noClearPattern, paused }

/// What Wellness Insights shows.
sealed class WellnessAnalysis {
  const WellnessAnalysis();
}

class WellnessCards extends WellnessAnalysis {
  const WellnessCards(this.cards, {required this.entriesAnalyzed});

  /// At most 3.
  final List<WellnessCard> cards;
  final int entriesAnalyzed;
}

class WellnessAbstain extends WellnessAnalysis {
  const WellnessAbstain(this.reason, {this.have = 0, this.need = 0});

  final WellnessAbstainReason reason;
  final int have;
  final int need;
}

/// Recent entries mention crisis: show crisis resources, no generated text.
class WellnessCrisis extends WellnessAnalysis {
  const WellnessCrisis();
}

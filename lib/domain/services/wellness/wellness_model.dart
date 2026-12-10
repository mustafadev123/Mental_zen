import '../../models/reflective_prompt.dart';
import '../../models/wellness_insight.dart';
import '../crisis_safety.dart';
import '../prompt_safety_filter.dart';
import 'coping_strategies.dart';
import 'redactor.dart';

/// Why Analyzer B could not run.
enum WellnessModelFailure {
  /// Switched off or not configured on the server.
  off,

  /// Consent missing on the server side.
  notAllowed,

  /// Network, timeout or model error.
  unavailable,
}

class WellnessModelException implements Exception {
  const WellnessModelException(this.failure);

  final WellnessModelFailure failure;

  @override
  String toString() => 'WellnessModelException($failure)';
}

/// The server's reply: crisis (no text) or raw cards to validate.
class WellnessModelReply {
  const WellnessModelReply({required this.crisis, required this.cards});

  final bool crisis;
  final List<Object?> cards;
}

/// Analyzer B's transport (the analyzeWellnessEntries Cloud Function).
abstract interface class WellnessModelClient {
  Future<WellnessModelReply> analyze(List<Map<String, Object?>> entries);
}

/// What leaves the device, and how replies become cards.
abstract final class WellnessModelRequest {
  static const int maxEntries = 20;
  static const int maxChars = 800;

  static const _weekdays = [
    'Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', //
    'Sunday',
  ];

  /// Newest [maxEntries] entries, redacted then trimmed. Crisis entries are
  /// never included (the analyzer's selection already removed them; this
  /// checks again). [removed] counts the personal details redacted.
  static ({List<Map<String, Object?>> entries, int removed}) build(
    List<WellnessEntry> selected,
  ) {
    final newest = [...selected]
      ..sort((a, b) => b.localDate.compareTo(a.localDate));
    var removed = 0;
    final entries = <Map<String, Object?>>[];
    for (final entry in newest) {
      if (entries.length == maxEntries) break;
      if (CrisisSafety.containsCrisisPhrase(entry.text)) continue;
      final redaction = Redactor.redact(entry.text.trim());
      removed += redaction.total;
      final text = redaction.text.length > maxChars
          ? redaction.text.substring(0, maxChars)
          : redaction.text;
      entries.add({
        'weekday': _weekdays[DateTime.parse(entry.localDate).weekday - 1],
        'tags': entry.tags.take(5).toList(),
        'text': text,
      });
    }
    return (entries: entries, removed: removed);
  }

  /// Valid, safe cards only (the server filters too), at most 3.
  static List<WellnessCard> cardsFrom(List<Object?> raw) {
    final cards = <WellnessCard>[];
    for (final item in raw) {
      if (item is! Map || cards.length == 3) continue;
      final kind = WellnessKind.fromId(item['kind']);
      final theme = item['theme'];
      final text = item['text'];
      final basis = item['basis'];
      final support = item['supportCount'];
      final confidence = PromptConfidence.values
          .where((c) => c.name == item['confidence'])
          .firstOrNull;
      final tone = item['tone'];
      if (kind == null ||
          theme is! String ||
          text is! String ||
          basis is! String ||
          support is! int ||
          support < 3 ||
          confidence == null ||
          (tone != 'negative' && tone != 'positive') ||
          PromptSafetyFilter.statementViolation(text) != null ||
          CrisisSafety.containsCrisisPhrase('$text $basis')) {
        continue;
      }
      final (resource, coping) = CopingStrategies.forThemes([
        theme,
      ], negative: tone == 'negative');
      cards.add(
        WellnessCard(
          key: 'model_${kind.id}_${theme.toLowerCase()}',
          kind: kind,
          text: text,
          basis: basis,
          sampleSize: support,
          confidence: confidence,
          source: WellnessSource.model,
          copingResourceId: resource,
          copingText: coping,
        ),
      );
    }
    return cards;
  }
}

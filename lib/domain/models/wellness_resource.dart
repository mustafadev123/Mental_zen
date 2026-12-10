/// Resource categories (Section 5).
enum ResourceCategory {
  breathing('breathing', 'Breathing'),
  grounding('grounding', 'Grounding'),
  sleep('sleep', 'Sleep'),
  stress('stress', 'Stress & self-care'),
  crisis('crisis', 'Crisis support');

  const ResourceCategory(this.id, this.label);

  final String id;
  final String label;

  static ResourceCategory? fromId(Object? id) =>
      values.where((c) => c.id == id).firstOrNull;
}

/// A cited coping resource (resources/{resId}). Every resource names its
/// source; crisis resources are flagged so they can be shown first.
class WellnessResource {
  const WellnessResource({
    required this.id,
    required this.title,
    required this.category,
    required this.summary,
    required this.source,
    required this.sourceUrl,
    this.steps = const [],
    this.isCrisis = false,
  });

  final String id;
  final String title;
  final ResourceCategory category;
  final String summary;

  /// Short how-to steps, shown in the app so they work offline.
  final List<String> steps;

  /// The organization cited, e.g. "National Institute of Mental Health".
  final String source;
  final String sourceUrl;
  final bool isCrisis;

  /// Null if the map is not a valid resource.
  static WellnessResource? fromMap(String id, Map<String, Object?> map) {
    final category = ResourceCategory.fromId(map['category']);
    final title = map['title'];
    final summary = map['summary'];
    final source = map['source'];
    final sourceUrl = map['sourceUrl'];
    if (category == null ||
        title is! String ||
        summary is! String ||
        source is! String ||
        sourceUrl is! String ||
        !sourceUrl.startsWith('https://')) {
      return null;
    }
    final steps = map['steps'];
    return WellnessResource(
      id: id,
      title: title,
      category: category,
      summary: summary,
      source: source,
      sourceUrl: sourceUrl,
      steps: steps is List ? steps.whereType<String>().toList() : const [],
      isCrisis: map['isCrisis'] == true,
    );
  }
}

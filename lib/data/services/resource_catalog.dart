import '../../domain/models/wellness_resource.dart';

abstract final class ResourceCatalog {
  static const crisis = WellnessResource(
    id: '988',
    title: '988 Suicide & Crisis Lifeline',
    category: 'Crisis',
    summary:
        'Call or text 988 for immediate crisis support in the United States.',
    url: 'https://988lifeline.org/',
    source: '988 Suicide & Crisis Lifeline',
  );

  static const entries = [
    crisis,
    WellnessResource(
      id: 'nimh-breathing',
      title: 'Caring for Your Mental Health',
      category: 'Grounding',
      summary: 'National guidance for coping, stress, and mental wellbeing.',
      url: 'https://www.nimh.nih.gov/health/topics/caring-for-your-mental-health',
      source: 'National Institute of Mental Health',
    ),
    WellnessResource(
      id: 'nih-sleep',
      title: 'How Much Sleep Is Enough?',
      category: 'Sleep',
      summary: 'National sleep guidance and practical expectations.',
      url: 'https://www.nhlbi.nih.gov/health/sleep/how-much-sleep',
      source: 'National Institutes of Health',
    ),
  ];
}

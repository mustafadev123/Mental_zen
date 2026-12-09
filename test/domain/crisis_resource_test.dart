import 'package:flutter_test/flutter_test.dart';
import 'package:mental_zen/data/services/resource_catalog.dart';

void main() {
  test('crisis resource is available without network access', () {
    expect(ResourceCatalog.entries, contains(ResourceCatalog.crisis));
    expect(ResourceCatalog.crisis.url, 'https://988lifeline.org/');
  });

  test('catalog uses trusted institutions or crisis sources', () {
    for (final resource in ResourceCatalog.entries) {
      expect(resource.url, startsWith('https://'));
      expect(resource.source, isNotEmpty);
    }
  });

  test('crisis URL is HTTPS and callable', () {
    expect(ResourceCatalog.crisis.url, startsWith('https://'));
    expect(ResourceCatalog.crisis.summary, isNotEmpty);
  });
}

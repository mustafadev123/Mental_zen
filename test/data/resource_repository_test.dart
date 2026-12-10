import 'dart:io';

import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mental_zen/data/repositories/firestore_resource_repository.dart';
import 'package:mental_zen/data/services/bundled_resources.dart';
import 'package:mental_zen/domain/models/wellness_resource.dart';

import '../support/fakes.dart';

void main() {
  group('bundled catalog', () {
    final bundled = BundledResources.parse(
      File(BundledResources.asset).readAsStringSync(),
    );

    test('every resource is valid, cited over https and uniquely named', () {
      expect(bundled, hasLength(10));
      expect(bundled.map((r) => r.id).toSet(), hasLength(bundled.length));
      for (final resource in bundled) {
        expect(resource.sourceUrl, startsWith('https://'));
        expect(resource.source, isNotEmpty);
        expect(resource.id, matches(RegExp(r'^[a-z0-9-]{1,64}$')));
      }
    });

    test('covers every category and includes crisis lines', () {
      expect(
        bundled.map((r) => r.category).toSet(),
        ResourceCategory.values.toSet(),
      );
      expect(
        bundled.where((r) => r.isCrisis).map((r) => r.id),
        containsAll(['988-lifeline', 'crisis-text-line', 'find-a-helpline']),
      );
    });

    test('skips malformed entries instead of failing', () {
      final parsed = BundledResources.parse('''[
        {"title": "No id", "category": "sleep", "summary": "s",
         "source": "x", "sourceUrl": "https://x.org"},
        {"id": "plain-http", "title": "t", "category": "sleep",
         "summary": "s", "source": "x", "sourceUrl": "http://x.org"},
        {"id": "unknown", "title": "t", "category": "astrology",
         "summary": "s", "source": "x", "sourceUrl": "https://x.org"},
        {"id": "ok", "title": "t", "category": "sleep", "summary": "s",
         "source": "x", "sourceUrl": "https://x.org"}
      ]''');
      expect(parsed.map((r) => r.id), ['ok']);
    });
  });

  group('FirestoreResourceRepository', () {
    late FakeFirebaseFirestore db;
    late FirestoreResourceRepository repository;

    setUp(() {
      db = FakeFirebaseFirestore();
      repository = FirestoreResourceRepository(
        db,
        () async => InMemoryResourceRepository.sampleResources,
        uid: 'alice',
      );
    });

    test('shows the bundled copy first, crisis support on top', () async {
      final first = await repository.watchResources().first;
      expect(first.first.isCrisis, isTrue);
      expect(first.map((r) => r.id), [
        '988-lifeline',
        'box-breathing',
        'nhlbi-sleep-habits',
      ]);
    });

    test('collection entries override and extend the bundled copy', () async {
      await db.doc('resources/box-breathing').set({
        'title': 'Box breathing (updated)',
        'category': 'breathing',
        'summary': 'Updated summary.',
        'source': 'Cleveland Clinic',
        'sourceUrl':
            'https://health.clevelandclinic.org/box-breathing-benefits',
      });
      await db.doc('resources/a-new-one').set({
        'title': 'A new grounding idea',
        'category': 'grounding',
        'summary': 's',
        'source': 'URMC',
        'sourceUrl': 'https://www.urmc.rochester.edu/',
      });
      await db.doc('resources/broken').set({'title': 'No category'});

      final merged = await repository.watchResources().elementAt(1);
      expect(merged.map((r) => r.id), [
        '988-lifeline',
        'box-breathing',
        'a-new-one',
        'nhlbi-sleep-habits',
      ]);
      expect(
        merged.firstWhere((r) => r.id == 'box-breathing').title,
        'Box breathing (updated)',
      );
    });

    test('saves, removes and clears bookmarks with only savedAt', () async {
      await repository.save('box-breathing');
      await repository.save('nhlbi-sleep-habits');
      final doc = await db
          .doc('users/alice/savedResources/box-breathing')
          .get();
      expect(doc.data()!.keys, ['savedAt']);
      expect(await repository.watchSaved().first, {
        'box-breathing',
        'nhlbi-sleep-habits',
      });

      await repository.unsave('box-breathing');
      expect(await repository.watchSaved().first, {'nhlbi-sleep-habits'});

      await repository.clearSaved();
      expect(await repository.watchSaved().first, isEmpty);
    });
  });
}

import 'package:cloud_firestore/cloud_firestore.dart';

import '../../domain/models/wellness_resource.dart';
import '../../domain/repositories/resource_repository.dart';
import '../../domain/repositories/save_outcome.dart';
import 'firestore_write.dart';

/// resources/{resId} (read-only to clients) merged over the bundled catalog,
/// and users/{uid}/savedResources/{resId} {savedAt}.
class FirestoreResourceRepository implements ResourceRepository {
  FirestoreResourceRepository(this._db, this._loadBundled, {required this.uid});

  final FirebaseFirestore _db;
  final String uid;
  final Future<List<WellnessResource>> Function() _loadBundled;

  CollectionReference<Map<String, Object?>> get _saved =>
      _db.collection('users').doc(uid).collection('savedResources');

  @override
  Stream<List<WellnessResource>> watchResources() async* {
    final bundled = await _loadBundled();
    yield sortResources(bundled);
    try {
      await for (final query in _db.collection('resources').snapshots()) {
        // Entries from the collection replace bundled ones with the same id.
        final merged = {for (final r in bundled) r.id: r};
        for (final doc in query.docs) {
          final resource = WellnessResource.fromMap(doc.id, doc.data());
          if (resource != null) merged[resource.id] = resource;
        }
        yield sortResources(merged.values);
      }
    } on Object {
      // Offline or unavailable: the bundled copy already shown stays.
    }
  }

  /// Crisis support first, then by category and title.
  static List<WellnessResource> sortResources(
    Iterable<WellnessResource> resources,
  ) {
    return resources.toList()..sort((a, b) {
      if (a.isCrisis != b.isCrisis) return a.isCrisis ? -1 : 1;
      final byCategory = a.category.index.compareTo(b.category.index);
      return byCategory != 0 ? byCategory : a.title.compareTo(b.title);
    });
  }

  @override
  Stream<Set<String>> watchSaved() =>
      _saved.snapshots().map((q) => {for (final d in q.docs) d.id});

  @override
  Future<SaveOutcome> save(String resourceId) => awaitWrite(
    _saved.doc(resourceId).set({'savedAt': FieldValue.serverTimestamp()}),
  );

  @override
  Future<SaveOutcome> unsave(String resourceId) =>
      awaitWrite(_saved.doc(resourceId).delete());

  @override
  Future<SaveOutcome> clearSaved() async {
    final saved = await _saved.get();
    final batch = _db.batch();
    for (final doc in saved.docs) {
      batch.delete(doc.reference);
    }
    return awaitWrite(batch.commit());
  }
}

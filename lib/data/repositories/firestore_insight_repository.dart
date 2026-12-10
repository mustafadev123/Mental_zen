import 'package:cloud_firestore/cloud_firestore.dart';

import '../../domain/models/reflective_prompt.dart';
import '../../domain/repositories/insight_repository.dart';
import '../../domain/repositories/save_outcome.dart';
import 'firestore_write.dart';

/// users/{uid}/insights/{localDate}_{promptKey}: one document per prompt and
/// day, so changing feedback updates it instead of adding another.
class FirestoreInsightRepository implements InsightRepository {
  FirestoreInsightRepository(this._db, {required this.uid});

  final FirebaseFirestore _db;
  final String uid;

  CollectionReference<Map<String, Object?>> get _insights =>
      _db.collection('users').doc(uid).collection('insights');

  /// Tag names are user-chosen, so the key is reduced to id-safe characters.
  static String docId(String localDate, String key) =>
      '${localDate}_${key.toLowerCase().replaceAll(RegExp(r'[^a-z0-9_-]'), '-')}';

  @override
  Stream<Map<String, PromptFeedback>> watchFeedback(String localDate) {
    return _insights.where('localDate', isEqualTo: localDate).snapshots().map((
      query,
    ) {
      final result = <String, PromptFeedback>{};
      for (final doc in query.docs) {
        final data = doc.data();
        final feedback = PromptFeedback.fromId(data['feedback']);
        final key = data['key'];
        if (feedback != null && key is String) result[key] = feedback;
      }
      return result;
    });
  }

  @override
  Future<SaveOutcome> recordFeedback(
    ReflectivePrompt prompt,
    PromptFeedback feedback, {
    required String localDate,
  }) async {
    final doc = _insights.doc(docId(localDate, prompt.key));
    if (await _exists(doc)) {
      return awaitWrite(
        doc.update({
          'feedback': feedback.id,
          'updatedAt': FieldValue.serverTimestamp(),
        }),
      );
    }
    return awaitWrite(
      doc.set({
        'key': prompt.key,
        'type': prompt.pattern.id,
        'text': prompt.question,
        'basis': prompt.basis,
        // General and steady prompts make no pattern claim: stored as low.
        'confidence': (prompt.confidence ?? PromptConfidence.low).name,
        'source': prompt.source.name,
        'localDate': localDate,
        'feedback': feedback.id,
        'createdAt': FieldValue.serverTimestamp(),
        'updatedAt': FieldValue.serverTimestamp(),
      }),
    );
  }

  Future<bool> _exists(DocumentReference<Map<String, Object?>> doc) async {
    try {
      return (await doc.get(const GetOptions(source: Source.cache))).exists;
    } on FirebaseException {
      try {
        return (await doc
                .get(const GetOptions(source: Source.server))
                .timeout(const Duration(seconds: 2)))
            .exists;
      } on Object {
        return false;
      }
    }
  }

  @override
  Future<int> deleteAll() async {
    var removed = 0;
    // Batches hold at most 500 writes.
    while (true) {
      final page = await _insights.limit(400).get();
      if (page.docs.isEmpty) return removed;
      final batch = _db.batch();
      for (final doc in page.docs) {
        batch.delete(doc.reference);
      }
      await batch.commit();
      removed += page.docs.length;
    }
  }
}

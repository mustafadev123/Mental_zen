import 'package:cloud_firestore/cloud_firestore.dart';

import '../../domain/models/mood_check_in.dart';
import '../../domain/repositories/mood_repository.dart';
import '../../domain/repositories/save_outcome.dart';
import '../../domain/services/text_cipher.dart';
import 'firestore_write.dart';

/// users/{uid}/moods/{yyyy-MM-dd}. The document id is the local date, so
/// there is exactly one check-in per local day.
class FirestoreMoodRepository implements MoodRepository {
  FirestoreMoodRepository(this._db, this._cipher, {required this.uid});

  final FirebaseFirestore _db;
  final String uid;
  final TextCipher _cipher;

  CollectionReference<Map<String, Object?>> get _moods =>
      _db.collection('users').doc(uid).collection('moods');

  String _noteContext(String localDate) => 'users/$uid/moods/$localDate/note';

  @override
  Stream<MoodCheckIn?> watchDay(String localDate) {
    return _moods
        .doc(localDate)
        .snapshots(includeMetadataChanges: true)
        .asyncMap((snapshot) async {
          if (!snapshot.exists) return null;
          return _fromSnapshot(snapshot, decryptNote: true);
        });
  }

  @override
  Stream<List<MoodCheckIn>> watchRange(String fromDate, String toDate) {
    // Aggregate views (Insights, the prompt engine) never decrypt notes.
    return _moods
        .where('localDate', isGreaterThanOrEqualTo: fromDate)
        .where('localDate', isLessThanOrEqualTo: toDate)
        .orderBy('localDate')
        .snapshots(includeMetadataChanges: true)
        .asyncMap(
          (query) => Future.wait(
            query.docs.map((doc) => _fromSnapshot(doc, decryptNote: false)),
          ),
        );
  }

  @override
  Future<List<MoodCheckIn>> exportAll() async {
    final query = await _moods.orderBy('localDate').get();
    return Future.wait(
      query.docs.map((doc) => _fromSnapshot(doc, decryptNote: true)),
    );
  }

  @override
  Future<SaveOutcome> save(MoodCheckIn checkIn) async {
    final doc = _moods.doc(checkIn.localDate);
    final note = checkIn.note?.trim();
    final sealed = note == null || note.isEmpty
        ? null
        : await _cipher.seal(note, context: _noteContext(checkIn.localDate));

    final exists = await _existsLocally(doc);
    final data = <String, Object?>{
      'score': checkIn.score,
      'tags': checkIn.tags,
      'localDate': checkIn.localDate,
      'timezone': checkIn.timezone,
      'updatedAt': FieldValue.serverTimestamp(),
    };
    if (sealed != null) {
      data['noteCiphertext'] = sealed.ciphertext;
      data['noteIv'] = sealed.iv;
    }

    if (exists) {
      // Re-opening the same day edits the existing check-in.
      if (sealed == null) {
        data['noteCiphertext'] = FieldValue.delete();
        data['noteIv'] = FieldValue.delete();
      }
      return awaitWrite(doc.set(data, SetOptions(merge: true)));
    }
    data['createdAt'] = FieldValue.serverTimestamp();
    return awaitWrite(doc.set(data));
  }

  @override
  Future<void> delete(String localDate) async {
    await awaitWrite(_moods.doc(localDate).delete());
  }

  /// Uses the offline cache first (Today keeps the day's document watched),
  /// then the server; with neither available the day is treated as new.
  Future<bool> _existsLocally(
    DocumentReference<Map<String, Object?>> doc,
  ) async {
    try {
      return (await doc.get(const GetOptions(source: Source.cache))).exists;
    } on FirebaseException {
      try {
        return (await doc.get().timeout(const Duration(seconds: 2))).exists;
      } catch (_) {
        return false;
      }
    }
  }

  Future<MoodCheckIn> _fromSnapshot(
    DocumentSnapshot<Map<String, Object?>> snapshot, {
    required bool decryptNote,
  }) async {
    final data = snapshot.data()!; // Pending server timestamps read as null.

    final localDate = data['localDate'] as String? ?? snapshot.id;
    String? note;
    final ciphertext = data['noteCiphertext'] as String?;
    final iv = data['noteIv'] as String?;
    if (decryptNote && ciphertext != null && iv != null) {
      try {
        note = await _cipher.open(
          SealedText(ciphertext: ciphertext, iv: iv),
          context: _noteContext(localDate),
        );
      } on DecryptionException {
        note = null;
      }
    }
    final updated = data['updatedAt'];
    return MoodCheckIn(
      score: (data['score'] as num).toInt(),
      localDate: localDate,
      utcTimestamp: updated is Timestamp
          ? updated.toDate().toUtc()
          : DateTime.now().toUtc(),
      timezone: data['timezone'] as String? ?? 'UTC',
      tags: List<String>.from(data['tags'] as List? ?? const []),
      note: note,
      syncPending: snapshot.metadata.hasPendingWrites,
    );
  }
}

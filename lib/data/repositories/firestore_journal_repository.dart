import 'package:cloud_firestore/cloud_firestore.dart';

import '../../domain/models/journal_entry.dart';
import '../../domain/repositories/journal_repository.dart';
import '../../domain/repositories/save_outcome.dart';
import '../../domain/services/text_cipher.dart';
import 'firestore_write.dart';

/// users/{uid}/entries/{entryId}. Bodies are sealed with AES-GCM before they
/// leave the device; Firestore only ever stores ciphertext and IV.
class FirestoreJournalRepository implements JournalRepository {
  FirestoreJournalRepository(this._db, this._cipher, {required this.uid});

  final FirebaseFirestore _db;
  final String uid;
  final TextCipher _cipher;

  /// Decrypted bodies, so list updates (e.g. a sync acknowledgement) don't
  /// decrypt every entry again. Keyed by entry id + ciphertext, never
  /// ciphertext alone: a ciphertext copied onto another entry must still go
  /// through decryption and fail its AAD check.
  final Map<String, String?> _plaintextCache = {};

  static String _cacheKey(String id, String ciphertext) => '$id/$ciphertext';

  CollectionReference<Map<String, Object?>> get _entries =>
      _db.collection('users').doc(uid).collection('entries');

  String _context(String id) => 'users/$uid/entries/$id';

  @override
  String newId() => _entries.doc().id;

  @override
  Stream<List<JournalEntry>> watchAll() {
    return _entries
        .orderBy('localDate', descending: true)
        .orderBy('updatedAt', descending: true)
        .snapshots(includeMetadataChanges: true)
        .asyncMap((query) => Future.wait(query.docs.map(_fromSnapshot)));
  }

  @override
  Stream<JournalEntry?> watch(String id) {
    return _entries
        .doc(id)
        .snapshots(includeMetadataChanges: true)
        .asyncMap((doc) async => doc.exists ? _fromSnapshot(doc) : null);
  }

  @override
  Future<SaveOutcome> create(String id, JournalDraft draft) async {
    final data = await _encode(id, draft);
    if (draft.moodRef == null) data.remove('moodRef');
    data['createdAt'] = FieldValue.serverTimestamp();
    data['version'] = 1;
    return awaitWrite(_entries.doc(id).set(data));
  }

  @override
  Future<SaveOutcome> update(
    String id,
    JournalDraft draft, {
    required int version,
  }) async {
    final data = await _encode(id, draft);
    data['version'] = version;
    data['moodRef'] = draft.moodRef == null
        ? FieldValue.delete()
        : data['moodRef'];
    return awaitWrite(_entries.doc(id).update(data));
  }

  @override
  Future<void> delete(String id) async {
    await awaitWrite(_entries.doc(id).delete());
  }

  Future<Map<String, Object?>> _encode(String id, JournalDraft draft) async {
    final sealed = await _cipher.seal(draft.body, context: _context(id));
    _plaintextCache[_cacheKey(id, sealed.ciphertext)] = draft.body;
    final moodRef = draft.moodRef;
    return {
      'ciphertext': sealed.ciphertext,
      'iv': sealed.iv,
      'tags': draft.tags,
      'localDate': draft.localDate,
      'updatedAt': FieldValue.serverTimestamp(),
      'moodRef': moodRef == null
          ? null
          : _db.collection('users').doc(uid).collection('moods').doc(moodRef),
    };
  }

  Future<JournalEntry> _fromSnapshot(
    DocumentSnapshot<Map<String, Object?>> snapshot,
  ) async {
    final data = snapshot.data()!; // Pending server timestamps read as null.

    final ciphertext = data['ciphertext'] as String;
    final key = _cacheKey(snapshot.id, ciphertext);
    final body = _plaintextCache.containsKey(key)
        ? _plaintextCache[key]
        : await _decrypt(snapshot.id, ciphertext, data['iv'] as String);
    _plaintextCache[key] = body;
    final moodRef = data['moodRef'];
    return JournalEntry(
      id: snapshot.id,
      body: body,
      tags: List<String>.from(data['tags'] as List? ?? const []),
      localDate: data['localDate'] as String,
      version: (data['version'] as num?)?.toInt() ?? 1,
      createdAt: (data['createdAt'] as Timestamp?)?.toDate(),
      updatedAt: (data['updatedAt'] as Timestamp?)?.toDate(),
      moodRef: moodRef is DocumentReference ? moodRef.id : null,
      syncPending: snapshot.metadata.hasPendingWrites,
    );
  }

  Future<String?> _decrypt(String id, String ciphertext, String iv) async {
    try {
      return await _cipher.open(
        SealedText(ciphertext: ciphertext, iv: iv),
        context: _context(id),
      );
    } on DecryptionException {
      return null;
    }
  }
}

import 'package:cloud_firestore/cloud_firestore.dart';

import '../../domain/repositories/key_backup_repository.dart';
import '../../domain/services/key_vault.dart';

class FirestoreKeyBackupRepository implements KeyBackupRepository {
  FirestoreKeyBackupRepository(this._db, {required this.uid});

  final FirebaseFirestore _db;
  final String uid;

  DocumentReference<Map<String, Object?>> get _doc =>
      _db.collection('users').doc(uid).collection('settings').doc('keyBackup');

  @override
  Future<KeyBackup?> read() async =>
      KeyBackup.fromMap((await _doc.get()).data());

  @override
  Future<void> write(KeyBackup backup) =>
      _doc.set({...backup.toMap(), 'updatedAt': FieldValue.serverTimestamp()});
}

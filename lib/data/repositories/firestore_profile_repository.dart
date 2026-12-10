import 'package:cloud_firestore/cloud_firestore.dart';

import '../../domain/models/reminder_settings.dart';
import '../../domain/models/user_profile.dart';
import '../../domain/repositories/profile_repository.dart';

class FirestoreProfileRepository implements ProfileRepository {
  FirestoreProfileRepository(this._db);

  final FirebaseFirestore _db;

  DocumentReference<Map<String, Object?>> _doc(String uid) =>
      _db.collection('users').doc(uid);

  @override
  Stream<UserProfile?> watch(String uid) {
    return _doc(uid).snapshots().map((snapshot) {
      final data = snapshot.data();
      if (!snapshot.exists || data == null) return null;
      final created = data['createdAt'];
      return UserProfile(
        uid: uid,
        timezone: data['timezone'] as String? ?? 'UTC',
        aiConsent: AiConsent.fromMap(
          (data['aiConsent'] as Map?)?.cast<String, Object?>(),
        ),
        createdAt: created is Timestamp ? created.toDate() : null,
      );
    });
  }

  @override
  Future<void> completeOnboarding({
    required String uid,
    required String timezone,
    required bool remindersOptIn,
  }) async {
    final batch = _db.batch()
      ..set(_doc(uid), {
        'createdAt': FieldValue.serverTimestamp(),
        'updatedAt': FieldValue.serverTimestamp(),
        'timezone': timezone,
        'aiConsent': const AiConsent().toMap(),
      })
      ..set(_doc(uid).collection('settings').doc('reminders'), {
        ...ReminderSettings.defaults(
          timezone: timezone,
          enabled: remindersOptIn,
        ).toMap(),
        'updatedAt': FieldValue.serverTimestamp(),
      });
    await batch.commit();
  }

  @override
  Future<void> updateConsent(String uid, AiConsent consent) {
    return _doc(uid).update({
      'aiConsent': consent.toMap(),
      'updatedAt': FieldValue.serverTimestamp(),
    });
  }
}

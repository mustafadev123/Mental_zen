import 'package:cloud_firestore/cloud_firestore.dart';

import '../../domain/models/reminder_settings.dart';
import '../../domain/repositories/reminder_repository.dart';
import '../../domain/repositories/save_outcome.dart';
import '../../domain/services/timezone_source.dart';
import 'firestore_write.dart';

/// Every write sends the full validated settings (the rules check the whole
/// document) with the device's current timezone, so reminders follow the
/// user when they travel.
class FirestoreReminderRepository implements ReminderRepository {
  FirestoreReminderRepository(this._db, this._timezones, {required this.uid});

  static const int maxTokens = 5;

  final FirebaseFirestore _db;
  final TimezoneSource _timezones;
  final String uid;

  DocumentReference<Map<String, Object?>> get _settings =>
      _db.collection('users').doc(uid).collection('settings').doc('reminders');

  @override
  Stream<ReminderSettings?> watchSettings() {
    return _settings.snapshots().map((doc) {
      final data = doc.data();
      if (data == null) return null;
      final resumed = data['resumedAt'];
      return ReminderSettings.fromMap(
        data,
        fallbackTimezone: '',
        resumedAt: resumed is Timestamp ? resumed.toDate() : null,
      );
    });
  }

  Future<SaveOutcome> _write(
    ReminderSettings settings, [
    Map<String, Object?> extra = const {},
  ]) async {
    final timezone = await _timezones.currentIana();
    return awaitWrite(
      _settings.set({
        ...settings.copyWith(timezone: timezone).toMap(),
        ...extra,
        'updatedAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true)),
    );
  }

  @override
  Future<SaveOutcome> save(ReminderSettings settings) => _write(settings);

  @override
  Future<SaveOutcome> resume(ReminderSettings settings) =>
      _write(settings, {'resumedAt': FieldValue.serverTimestamp()});

  @override
  Future<SaveOutcome> addToken(ReminderSettings settings, String token) {
    final others = settings.tokens.where((t) => t != token).toList();
    final kept = others.length < maxTokens
        ? others
        : others.sublist(others.length - (maxTokens - 1));
    return _write(settings, {
      'tokens': [...kept, token],
    });
  }

  @override
  Stream<List<ReminderEvent>> watchLog({int limit = 30}) {
    return _db
        .collection('users')
        .doc(uid)
        .collection('reminderLog')
        .orderBy('createdAt', descending: true)
        .limit(limit)
        .snapshots()
        .map(
          (query) => [
            for (final doc in query.docs)
              ?ReminderEvent.fromMap(
                doc.id,
                doc.data(),
                createdAt: switch (doc.data()['createdAt']) {
                  final Timestamp t => t.toDate(),
                  _ => null,
                },
              ),
          ],
        );
  }
}

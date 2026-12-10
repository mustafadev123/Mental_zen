import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../../domain/repositories/account_repository.dart';

class FirestoreAccountRepository implements AccountRepository {
  FirestoreAccountRepository(
    this._db,
    this._functions,
    this._auth, {
    required this.uid,
  });

  final FirebaseFirestore _db;
  final FirebaseFunctions _functions;
  final FirebaseAuth _auth;
  final String uid;

  /// Every subcollection under users/{uid}. Deletion removes these first,
  /// the profile last, so a retry always finds the profile to finish with.
  static const subcollections = [
    'entries',
    'moods',
    'insights',
    'savedResources',
    'reminderLog',
    'settings',
  ];

  DocumentReference<Map<String, Object?>> get _user =>
      _db.collection('users').doc(uid);

  /// Timestamps as ISO 8601 (UTC), references as paths.
  static Object? jsonSafe(Object? value) => switch (value) {
    Timestamp() => value.toDate().toUtc().toIso8601String(),
    DocumentReference() => value.path,
    Map() => {for (final e in value.entries) '${e.key}': jsonSafe(e.value)},
    List() => [for (final v in value) jsonSafe(v)],
    _ => value,
  };

  Future<List<Map<String, Object?>>> _all(String collection) async {
    final query = await _user.collection(collection).get();
    return [
      for (final doc in query.docs)
        {'id': doc.id, ...(jsonSafe(doc.data())! as Map<String, Object?>)},
    ];
  }

  @override
  Future<Map<String, Object?>> exportRecords() async {
    final profile = (await _user.get()).data();
    final reminders =
        (await _user.collection('settings').doc('reminders').get()).data();
    return {
      'profile': jsonSafe(profile),
      // Device push tokens are not the user's content.
      'reminderSettings': reminders == null
          ? null
          : jsonSafe({...reminders}..remove('tokens')),
      'reminderLog': await _all('reminderLog'),
      'insights': await _all('insights'),
      'savedResources': await _all('savedResources'),
    };
  }

  @override
  Future<void> deleteAll() async {
    try {
      await _functions.httpsCallable('deleteMyAccount').call<void>();
      // The server removed the Auth user too; drop the local session.
      await _auth.signOut();
      return;
    } on FirebaseFunctionsException catch (error) {
      if (error.code == 'unauthenticated' ||
          error.code == 'permission-denied') {
        rethrow;
      }
      // Not deployed (Spark plan) or unreachable: delete from the app.
    }
    await _deleteFromClient();
  }

  /// Firebase only lets a recent sign-in delete an account; checked first so
  /// the data is never deleted while the account itself cannot be.
  static const recentSignIn = Duration(minutes: 4);

  /// The same order as the Function: documents, profile, then Auth.
  Future<void> _deleteFromClient() async {
    final signedIn = _auth.currentUser?.metadata.lastSignInTime;
    if (signedIn != null &&
        DateTime.now().difference(signedIn) > recentSignIn) {
      throw const RecentLoginRequired();
    }
    for (final name in subcollections) {
      final collection = _user.collection(name);
      while (true) {
        // Server reads: offline this fails fast instead of waiting forever
        // on deletes that cannot reach the server.
        final page = await collection
            .limit(400)
            .get(const GetOptions(source: Source.server));
        if (page.docs.isEmpty) break;
        final batch = _db.batch();
        for (final doc in page.docs) {
          batch.delete(doc.reference);
        }
        await batch.commit();
      }
    }
    await _user.delete();
    final user = _auth.currentUser;
    if (user == null) return;
    try {
      await user.delete();
    } on FirebaseAuthException catch (error) {
      if (error.code == 'requires-recent-login') {
        // Data is gone; signing in again lets a retry remove the account.
        await _auth.signOut();
        throw const RecentLoginRequired();
      }
      if (error.code != 'user-not-found') rethrow;
    }
  }
}

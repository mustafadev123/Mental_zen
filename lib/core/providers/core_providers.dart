import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/services/system_clock.dart';
import '../../domain/services/clock.dart';

/// Whether Firebase was initialised. False shows the setup screen instead of
/// any private screen.
final firebaseReadyProvider = Provider<bool>((ref) => Firebase.apps.isNotEmpty);

/// Injectable clock so domain logic and tests never read DateTime.now().
final clockProvider = Provider<Clock>((ref) => const SystemClock());

// Firebase SDK handles. Exposed as providers so tests can override them with
// fakes or emulator-backed instances instead of touching the singletons.
final firebaseAuthProvider = Provider<FirebaseAuth>(
  (ref) => FirebaseAuth.instance,
);

final firestoreProvider = Provider<FirebaseFirestore>(
  (ref) => FirebaseFirestore.instance,
);

final storageProvider = Provider<FirebaseStorage>(
  (ref) => FirebaseStorage.instance,
);

final functionsProvider = Provider<FirebaseFunctions>(
  (ref) => FirebaseFunctions.instance,
);

/// Emits the signed-in user, or null when signed out.
final authStateProvider = StreamProvider<User?>(
  (ref) => ref.watch(firebaseAuthProvider).authStateChanges(),
);

/// The current user's id, or null when signed out. Repositories scope every
/// read and write to users/{uid}.
final currentUidProvider = Provider<String?>(
  (ref) => ref.watch(authStateProvider).value?.uid,
);

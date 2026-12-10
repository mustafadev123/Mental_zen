import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/providers/core_providers.dart';
import '../../../data/repositories/firebase_auth_repository.dart';
import '../../../data/repositories/firestore_profile_repository.dart';
import '../../../data/services/device_timezone_source.dart';
import '../../../domain/models/user_profile.dart';
import '../../../domain/repositories/auth_repository.dart';
import '../../../domain/repositories/profile_repository.dart';
import '../../../domain/services/timezone_source.dart';

final authRepositoryProvider = Provider<AuthRepository>(
  (ref) => FirebaseAuthRepository(ref.watch(firebaseAuthProvider)),
);

final profileRepositoryProvider = Provider<ProfileRepository>(
  (ref) => FirestoreProfileRepository(ref.watch(firestoreProvider)),
);

final timezoneSourceProvider = Provider<TimezoneSource>(
  (ref) => const DeviceTimezoneSource(),
);

/// The signed-in user's profile; null until onboarding is complete.
final userProfileProvider = StreamProvider<UserProfile?>((ref) {
  final uid = ref.watch(currentUidProvider);
  if (uid == null) return Stream.value(null);
  return ref.watch(profileRepositoryProvider).watch(uid);
});

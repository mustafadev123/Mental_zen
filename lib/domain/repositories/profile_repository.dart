import '../models/user_profile.dart';

abstract interface class ProfileRepository {
  /// Emits the profile, or null before onboarding has created it.
  Stream<UserProfile?> watch(String uid);

  /// Creates the profile at the end of onboarding and records the optional
  /// reminder opt-in.
  Future<void> completeOnboarding({
    required String uid,
    required String timezone,
    required bool remindersOptIn,
  });

  Future<void> updateConsent(String uid, AiConsent consent);
}

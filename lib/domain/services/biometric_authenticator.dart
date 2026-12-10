/// Device biometric check (fingerprint or face). Implemented with local_auth;
/// faked in tests.
abstract interface class BiometricAuthenticator {
  /// True when the device has enrolled biometrics the app can use.
  Future<bool> isAvailable();

  /// Shows the system prompt. Returns true only on a successful match;
  /// cancellation and errors return false.
  Future<bool> authenticate(String reason);
}

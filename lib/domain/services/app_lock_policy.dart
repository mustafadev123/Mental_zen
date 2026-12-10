/// Pure rules for the app lock (Screen 1, "App lock on return").
abstract final class AppLockPolicy {
  /// Proposal default: lock after 5 minutes in the background.
  static const Duration defaultTimeout = Duration(minutes: 5);

  /// Choices offered on the Privacy and Data screen.
  static const List<Duration> timeoutChoices = [
    Duration(minutes: 1),
    Duration(minutes: 5),
    Duration(minutes: 15),
  ];

  static const int minPinLength = 4;
  static const int maxPinLength = 6;

  /// Wrong PINs allowed before a cooldown starts.
  static const int freeAttempts = 5;
  static const Duration baseLockout = Duration(seconds: 30);
  static const Duration maxLockout = Duration(minutes: 15);

  /// Whether returning to the app at [now] after going to the background at
  /// [backgroundedAt] must show the lock. A clock that moved backwards locks,
  /// because the elapsed time can no longer be trusted.
  static bool shouldLockOnResume({
    required DateTime backgroundedAt,
    required DateTime now,
    required Duration timeout,
  }) {
    final elapsed = now.difference(backgroundedAt);
    return elapsed.isNegative || elapsed >= timeout;
  }

  static bool isValidPin(String pin) =>
      pin.length >= minPinLength &&
      pin.length <= maxPinLength &&
      RegExp(r'^\d+$').hasMatch(pin);

  /// Cooldown after [failedAttempts] wrong PINs: none for the first 5, then
  /// 30 s doubling with each further failure, capped at 15 minutes.
  static Duration? lockoutFor(int failedAttempts) {
    if (failedAttempts < freeAttempts) return null;
    final doublings = failedAttempts - freeAttempts;
    if (doublings >= 5) return maxLockout;
    final lockout = baseLockout * (1 << doublings);
    return lockout > maxLockout ? maxLockout : lockout;
  }
}

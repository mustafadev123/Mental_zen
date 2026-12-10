import 'package:flutter_test/flutter_test.dart';
import 'package:mental_zen/core/security/pin_hasher.dart';
import 'package:mental_zen/domain/services/app_lock_policy.dart';

void main() {
  final backgrounded = DateTime.utc(2026, 12, 9, 21);
  const timeout = AppLockPolicy.defaultTimeout;

  group('shouldLockOnResume', () {
    test('does not lock before 5 minutes', () {
      expect(
        AppLockPolicy.shouldLockOnResume(
          backgroundedAt: backgrounded,
          now: backgrounded.add(const Duration(minutes: 4, seconds: 59)),
          timeout: timeout,
        ),
        isFalse,
      );
    });

    test('locks at exactly 5 minutes', () {
      expect(
        AppLockPolicy.shouldLockOnResume(
          backgroundedAt: backgrounded,
          now: backgrounded.add(timeout),
          timeout: timeout,
        ),
        isTrue,
      );
    });

    test('locks when the clock moved backwards', () {
      expect(
        AppLockPolicy.shouldLockOnResume(
          backgroundedAt: backgrounded,
          now: backgrounded.subtract(const Duration(minutes: 1)),
          timeout: timeout,
        ),
        isTrue,
      );
    });
  });

  test('PIN must be 4 to 6 digits', () {
    expect(AppLockPolicy.isValidPin('123'), isFalse);
    expect(AppLockPolicy.isValidPin('1234'), isTrue);
    expect(AppLockPolicy.isValidPin('123456'), isTrue);
    expect(AppLockPolicy.isValidPin('1234567'), isFalse);
    expect(AppLockPolicy.isValidPin('12a4'), isFalse);
  });

  test('cooldown starts after 5 wrong PINs, doubles and is capped', () {
    expect(AppLockPolicy.lockoutFor(4), isNull);
    expect(AppLockPolicy.lockoutFor(5), const Duration(seconds: 30));
    expect(AppLockPolicy.lockoutFor(6), const Duration(minutes: 1));
    expect(AppLockPolicy.lockoutFor(7), const Duration(minutes: 2));
    expect(AppLockPolicy.lockoutFor(50), AppLockPolicy.maxLockout);
  });

  group('PinHasher', () {
    const hasher = PinHasher(iterations: 1000);

    test('verifies the right PIN and rejects a wrong one', () async {
      final hashed = await hasher.hash('2468');
      Future<bool> check(String pin) => hasher.verify(
        pin,
        hash: hashed.hash,
        salt: hashed.salt,
        iterations: hashed.iterations,
      );
      expect(await check('2468'), isTrue);
      expect(await check('2469'), isFalse);
    });

    test('uses a fresh salt so equal PINs hash differently', () async {
      final a = await hasher.hash('2468');
      final b = await hasher.hash('2468');
      expect(a.salt, isNot(b.salt));
      expect(a.hash, isNot(b.hash));
      expect(a.hash, isNot(contains('2468')));
    });
  });
}

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/platform/secure_window.dart';
import '../../../core/providers/core_providers.dart';
import '../../../core/security/pin_hasher.dart';
import '../../../data/repositories/secure_app_lock_store.dart';
import '../../../data/services/local_biometric_authenticator.dart';
import '../../../domain/models/app_lock_settings.dart';
import '../../../domain/repositories/app_lock_store.dart';
import '../../../domain/services/app_lock_policy.dart';
import '../../../domain/services/biometric_authenticator.dart';
import '../../auth/application/auth_providers.dart';

final appLockStoreProvider = Provider<AppLockStore>(
  (ref) => SecureAppLockStore(),
);

final biometricAuthenticatorProvider = Provider<BiometricAuthenticator>(
  (ref) => LocalBiometricAuthenticator(),
);

final pinHasherProvider = Provider<PinHasher>((ref) => const PinHasher());

final secureWindowProvider = Provider<SecureWindow>(
  (ref) => const SecureWindow(),
);

/// Remembers, for this run of the app, whether the user was ever signed
/// out. A cold start with a remembered session locks; a fresh password or
/// Google sign-in does not, because the user just proved who they are.
class _SessionFlags {
  bool sawSignedOut = false;
}

final _sessionFlagsProvider = Provider<_SessionFlags>((ref) => _SessionFlags());

enum PinResult { success, wrong, lockedOut }

class AppLockState {
  const AppLockState({
    this.loaded = false,
    this.settings = const AppLockSettings(),
    this.biometricsAvailable = false,
    this.locked = false,
  });

  final bool loaded;
  final AppLockSettings settings;
  final bool biometricsAvailable;
  final bool locked;

  bool get enabled => settings.enabled && settings.hasPin;
  bool get canUseBiometrics =>
      enabled && settings.biometricsEnabled && biometricsAvailable;
  DateTime? get lockoutUntil => settings.lockoutUntil;

  AppLockState copyWith({
    bool? loaded,
    AppLockSettings? settings,
    bool? biometricsAvailable,
    bool? locked,
  }) => AppLockState(
    loaded: loaded ?? this.loaded,
    settings: settings ?? this.settings,
    biometricsAvailable: biometricsAvailable ?? this.biometricsAvailable,
    locked: locked ?? this.locked,
  );
}

final appLockControllerProvider =
    NotifierProvider<AppLockController, AppLockState>(AppLockController.new);

/// App lock: locks on cold start and after the configured time in the
/// background; unlocks with biometrics or the PIN.
class AppLockController extends Notifier<AppLockState> {
  String? _uid;
  DateTime? _backgroundedAt;
  bool _authInProgress = false;

  AppLockStore get _store => ref.read(appLockStoreProvider);
  DateTime _now() => ref.read(clockProvider).now();

  @override
  AppLockState build() {
    final auth = ref.watch(authStateProvider);
    final flags = ref.read(_sessionFlagsProvider);
    final uid = auth.value?.uid;
    _uid = uid;
    _backgroundedAt = null;
    if (uid == null) {
      if (auth.hasValue) flags.sawSignedOut = true;
      return AppLockState(loaded: !auth.isLoading);
    }
    final lockOnLoad = !flags.sawSignedOut;
    // Read dependencies now: if auth changes again, this build's Ref is
    // disposed before the load finishes.
    final store = ref.read(appLockStoreProvider);
    final biometrics = ref.read(biometricAuthenticatorProvider);
    Future(() => _load(uid, store, biometrics, lockOnLoad: lockOnLoad));
    return const AppLockState();
  }

  Future<void> _load(
    String uid,
    AppLockStore store,
    BiometricAuthenticator biometricAuthenticator, {
    required bool lockOnLoad,
  }) async {
    final settings = await store.read(uid);
    final biometrics = await biometricAuthenticator.isAvailable();
    if (!ref.mounted || _uid != uid) return;
    state = AppLockState(
      loaded: true,
      settings: settings,
      biometricsAvailable: biometrics,
      locked: lockOnLoad && settings.enabled && settings.hasPin,
    );
    await ref.read(secureWindowProvider).setSecure(state.enabled);
  }

  // Lifecycle --------------------------------------------------------------

  void onBackgrounded() {
    if (_authInProgress) return;
    _backgroundedAt = _now();
  }

  void onResumed() {
    if (_authInProgress) return;
    final since = _backgroundedAt;
    _backgroundedAt = null;
    if (since == null || !state.enabled || state.locked) return;
    if (AppLockPolicy.shouldLockOnResume(
      backgroundedAt: since,
      now: _now(),
      timeout: state.settings.timeout,
    )) {
      state = state.copyWith(locked: true);
    }
  }

  // Unlock -----------------------------------------------------------------

  Future<PinResult> unlockWithPin(String pin) async {
    final result = await _checkPin(pin);
    if (result == PinResult.success && ref.mounted) {
      state = state.copyWith(locked: false);
    }
    return result;
  }

  Future<bool> unlockWithBiometrics() async {
    if (!state.canUseBiometrics || _authInProgress) return false;
    _authInProgress = true;
    final bool ok;
    try {
      ok = await ref
          .read(biometricAuthenticatorProvider)
          .authenticate('Unlock Mental Zen');
    } finally {
      _authInProgress = false;
      _backgroundedAt = null;
    }
    if (!ok || !ref.mounted) return false;
    final settings = state.settings.copyWith(
      failedAttempts: 0,
      clearLockout: true,
    );
    state = state.copyWith(locked: false, settings: settings);
    await _persist(settings);
    return true;
  }

  // Settings (Privacy and Data → Security) ---------------------------------

  Future<void> enable(String pin) async {
    if (!AppLockPolicy.isValidPin(pin)) {
      throw ArgumentError('PIN must be 4 to 6 digits.');
    }
    final hash = await ref.read(pinHasherProvider).hash(pin);
    if (!ref.mounted) return;
    final settings = state.settings.copyWith(
      enabled: true,
      pinHash: hash.hash,
      pinSalt: hash.salt,
      pinIterations: hash.iterations,
      biometricsEnabled: state.biometricsAvailable,
      failedAttempts: 0,
      clearLockout: true,
    );
    state = state.copyWith(settings: settings, locked: false);
    await _persist(settings);
    await ref.read(secureWindowProvider).setSecure(true);
  }

  /// Turning the lock off needs the current PIN.
  Future<PinResult> disable(String pin) async {
    final result = await _checkPin(pin);
    if (result != PinResult.success || !ref.mounted) return result;
    final settings = AppLockSettings(timeout: state.settings.timeout);
    state = state.copyWith(settings: settings, locked: false);
    final uid = _uid;
    if (uid != null) await _store.clear(uid);
    await ref.read(secureWindowProvider).setSecure(false);
    return result;
  }

  Future<void> setTimeout(Duration timeout) async {
    final settings = state.settings.copyWith(timeout: timeout);
    state = state.copyWith(settings: settings);
    await _persist(settings);
  }

  Future<void> setBiometricsEnabled(bool enabled) async {
    final settings = state.settings.copyWith(biometricsEnabled: enabled);
    state = state.copyWith(settings: settings);
    await _persist(settings);
  }

  /// "Forgot PIN?": removes the lock on this device and signs out. Signing
  /// back in with the account password proves identity again.
  Future<void> forgetPinAndSignOut() async {
    final uid = _uid;
    if (uid != null) await _store.clear(uid);
    await ref.read(secureWindowProvider).setSecure(false);
    await ref.read(authRepositoryProvider).signOut();
  }

  // Internals --------------------------------------------------------------

  Future<PinResult> _checkPin(String pin) async {
    var settings = state.settings;
    final now = _now();
    final until = settings.lockoutUntil;
    if (until != null && now.isBefore(until)) return PinResult.lockedOut;
    if (!settings.hasPin) return PinResult.wrong;

    final ok = await ref
        .read(pinHasherProvider)
        .verify(
          pin,
          hash: settings.pinHash!,
          salt: settings.pinSalt!,
          iterations: settings.pinIterations,
        );
    if (!ref.mounted) return PinResult.wrong;

    if (ok) {
      settings = settings.copyWith(failedAttempts: 0, clearLockout: true);
    } else {
      final failed = settings.failedAttempts + 1;
      final lockout = AppLockPolicy.lockoutFor(failed);
      settings = settings.copyWith(
        failedAttempts: failed,
        lockoutUntil: lockout == null ? null : now.add(lockout),
        // An expired cooldown must not make this attempt look locked out.
        clearLockout: lockout == null,
      );
    }
    state = state.copyWith(settings: settings);
    await _persist(settings);
    if (ok) return PinResult.success;
    return settings.lockoutUntil == null
        ? PinResult.wrong
        : PinResult.lockedOut;
  }

  Future<void> _persist(AppLockSettings settings) async {
    final uid = _uid;
    if (uid != null) await _store.write(uid, settings);
  }
}

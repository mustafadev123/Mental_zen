import '../models/app_lock_settings.dart';

/// Persists app lock settings on this device, scoped to one account.
abstract interface class AppLockStore {
  Future<AppLockSettings> read(String uid);
  Future<void> write(String uid, AppLockSettings settings);
  Future<void> clear(String uid);
}

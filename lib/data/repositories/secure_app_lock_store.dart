import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../../domain/models/app_lock_settings.dart';
import '../../domain/repositories/app_lock_store.dart';

/// Keeps app lock settings in platform secure storage (Android Keystore,
/// iOS Keychain), never in Firestore: the lock protects this device only.
class SecureAppLockStore implements AppLockStore {
  SecureAppLockStore({FlutterSecureStorage? storage})
    : _storage = storage ?? const FlutterSecureStorage();

  final FlutterSecureStorage _storage;

  static String _key(String uid) => 'mental_zen_app_lock_v1_$uid';

  @override
  Future<AppLockSettings> read(String uid) async {
    final raw = await _storage.read(key: _key(uid));
    if (raw == null) return const AppLockSettings();
    try {
      return AppLockSettings.fromJson(jsonDecode(raw) as Map<String, Object?>);
    } on FormatException {
      return const AppLockSettings();
    }
  }

  @override
  Future<void> write(String uid, AppLockSettings settings) =>
      _storage.write(key: _key(uid), value: jsonEncode(settings.toJson()));

  @override
  Future<void> clear(String uid) => _storage.delete(key: _key(uid));
}

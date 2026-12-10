import 'dart:convert';
import 'dart:isolate';

import 'package:cryptography/cryptography.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../../domain/repositories/key_backup_repository.dart';
import '../../domain/services/key_vault.dart';

/// The raw journal key on this device (platform secure storage).
abstract interface class LocalKeyStore {
  Future<List<int>?> read();
  Future<void> write(List<int> key);
  Future<void> delete();
}

class SecureStorageKeyStore implements LocalKeyStore {
  SecureStorageKeyStore({required this.uid, FlutterSecureStorage? storage})
    : _storage = storage ?? const FlutterSecureStorage();

  final String uid;
  final FlutterSecureStorage _storage;

  // Same name as before key recovery existed, so existing keys still load.
  String get _name => 'mental_zen_journal_key_v1_$uid';

  @override
  Future<List<int>?> read() async {
    final stored = await _storage.read(key: _name);
    return stored == null ? null : base64Decode(stored);
  }

  @override
  Future<void> write(List<int> key) =>
      _storage.write(key: _name, value: base64Encode(key));

  @override
  Future<void> delete() => _storage.delete(key: _name);
}

/// Derives a 256-bit key from a passphrase (PBKDF2-HMAC-SHA256).
typedef KeyDerivation = Future<List<int>> Function(
  String passphrase,
  List<int> salt,
  int rounds,
);

Future<List<int>> _pbkdf2(String passphrase, List<int> salt, int rounds) async {
  final kdf = Pbkdf2(
    macAlgorithm: Hmac.sha256(),
    iterations: rounds,
    bits: 256,
  );
  final key = await kdf.deriveKeyFromPassword(
    password: passphrase,
    nonce: salt,
  );
  return key.extractBytes();
}

/// PBKDF2 off the UI thread: it takes about a second on a phone.
Future<List<int>> deriveInIsolate(
  String passphrase,
  List<int> salt,
  int rounds,
) => Isolate.run(() => _pbkdf2(passphrase, salt, rounds));

/// Wraps and unwraps the journal key with a passphrase.
class KeyWrapper {
  KeyWrapper({this.iterations = defaultIterations, KeyDerivation? derive})
    : _derive = derive ?? deriveInIsolate;

  static const int defaultIterations = 150000;

  final int iterations;
  final KeyDerivation _derive;
  final _aes = AesGcm.with256bits();
  static const _macLength = 16;
  static final _aad = utf8.encode('mental-zen-key-backup-v1');

  Future<KeyBackup> wrap(List<int> key, String passphrase) async {
    final salt = SecretKeyData.random(length: 16).bytes;
    final kek = await _derive(passphrase, salt, iterations);
    final box = await _aes.encrypt(
      key,
      secretKey: SecretKey(kek),
      nonce: _aes.newNonce(),
      aad: _aad,
    );
    return KeyBackup(
      salt: base64Encode(salt),
      iv: base64Encode(box.nonce),
      wrappedKey: base64Encode([...box.cipherText, ...box.mac.bytes]),
      iterations: iterations,
    );
  }

  /// Throws [WrongPassphraseException] when the passphrase does not match.
  Future<List<int>> unwrap(KeyBackup backup, String passphrase) async {
    final kek = await _derive(
      passphrase,
      base64Decode(backup.salt),
      backup.iterations,
    );
    final combined = base64Decode(backup.wrappedKey);
    if (combined.length <= _macLength) throw const WrongPassphraseException();
    final split = combined.length - _macLength;
    try {
      return await _aes.decrypt(
        SecretBox(
          combined.sublist(0, split),
          nonce: base64Decode(backup.iv),
          mac: Mac(combined.sublist(split)),
        ),
        secretKey: SecretKey(kek),
        aad: _aad,
      );
    } on SecretBoxAuthenticationError {
      throw const WrongPassphraseException();
    }
  }
}

class JournalKeyVault implements KeyVault {
  JournalKeyVault(this._local, this._backups, {KeyWrapper? wrapper})
    : _wrapper = wrapper ?? KeyWrapper();

  final LocalKeyStore _local;
  final KeyBackupRepository _backups;
  final KeyWrapper _wrapper;

  static Future<List<int>> _newKey() async =>
      (await AesGcm.with256bits().newSecretKey()).extractBytes();

  @override
  Future<KeyStatus> status() async {
    final key = await _local.read();
    final backup = await _backups.read();
    if (key != null) {
      return backup == null ? KeyStatus.noBackup : KeyStatus.ready;
    }
    if (backup != null) return KeyStatus.needsRestore;
    // Nothing anywhere yet (an account from before key recovery, or a
    // first run that skipped it): start a key so entries can be written.
    await _local.write(await _newKey());
    return KeyStatus.noBackup;
  }

  @override
  Future<void> create(String passphrase) async {
    var key = await _local.read();
    if (key == null) {
      key = await _newKey();
      await _local.write(key);
    }
    await _backups.write(await _wrapper.wrap(key, passphrase));
  }

  @override
  Future<void> restore(String passphrase) async {
    final backup = await _backups.read();
    if (backup == null) throw StateError('No key backup to restore.');
    final key = await _wrapper.unwrap(backup, passphrase);
    await _local.write(key);
  }

  @override
  Future<void> setPassphrase(String passphrase) async {
    final key = await _local.read();
    if (key == null) throw StateError('No key on this device.');
    await _backups.write(await _wrapper.wrap(key, passphrase));
  }

  @override
  Future<void> startOver(String passphrase) async {
    final key = await _newKey();
    // Back up first: if that fails, this device keeps no orphan key.
    await _backups.write(await _wrapper.wrap(key, passphrase));
    await _local.write(key);
  }

  @override
  Future<void> forgetLocal() => _local.delete();
}

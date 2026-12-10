import 'dart:convert';

import 'package:cryptography/cryptography.dart';

import '../../domain/services/text_cipher.dart';
import 'journal_key_vault.dart';

/// AES-256-GCM with a per-account key kept in platform secure storage. The
/// raw key never leaves the device; only a passphrase-wrapped copy is
/// backed up (see [JournalKeyVault]).
class AesGcmTextCipher implements TextCipher {
  AesGcmTextCipher({required this.uid, LocalKeyStore? store})
    : _store = store ?? SecureStorageKeyStore(uid: uid);

  final String uid;
  final LocalKeyStore _store;
  final AesGcm _algorithm = AesGcm.with256bits();
  Future<SecretKey>? _key;

  static const _macLength = 16;

  @override
  Future<SealedText> seal(String plaintext, {required String context}) async {
    final box = await _algorithm.encrypt(
      utf8.encode(plaintext),
      secretKey: await _loadOrCreateKey(),
      nonce: _algorithm.newNonce(),
      aad: utf8.encode(context),
    );
    return SealedText(
      ciphertext: base64Encode([...box.cipherText, ...box.mac.bytes]),
      iv: base64Encode(box.nonce),
    );
  }

  @override
  Future<String> open(SealedText sealed, {required String context}) async {
    try {
      final combined = base64Decode(sealed.ciphertext);
      if (combined.length < _macLength) throw const DecryptionException();
      final split = combined.length - _macLength;
      final box = SecretBox(
        combined.sublist(0, split),
        nonce: base64Decode(sealed.iv),
        mac: Mac(combined.sublist(split)),
      );
      final clear = await _algorithm.decrypt(
        box,
        secretKey: await _loadOrCreateKey(),
        aad: utf8.encode(context),
      );
      return utf8.decode(clear);
    } on DecryptionException {
      rethrow;
    } catch (_) {
      throw const DecryptionException();
    }
  }

  /// Cached so concurrent first calls cannot create two different keys.
  Future<SecretKey> _loadOrCreateKey() => _key ??= _readOrCreate();

  /// The app checks the key status before any private screen opens (a
  /// device that must restore from the backup never reaches this), so
  /// creating a key here only happens on first use.
  Future<SecretKey> _readOrCreate() async {
    final stored = await _store.read();
    if (stored != null) return SecretKey(stored);
    final key = await _algorithm.newSecretKey();
    await _store.write(await key.extractBytes());
    return key;
  }
}

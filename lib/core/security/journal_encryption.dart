import 'dart:convert';

import 'package:cryptography/cryptography.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../../domain/services/text_cipher.dart';

/// AES-256-GCM with a per-account key kept in platform secure storage. The
/// key never leaves the device (recovery-passphrase wrapping is added with
/// Privacy and Data).
class AesGcmTextCipher implements TextCipher {
  AesGcmTextCipher({required this.uid, FlutterSecureStorage? secureStorage})
    : _secureStorage = secureStorage ?? const FlutterSecureStorage();

  final String uid;
  final FlutterSecureStorage _secureStorage;
  final AesGcm _algorithm = AesGcm.with256bits();
  Future<SecretKey>? _key;

  static const _macLength = 16;
  String get _keyName => 'mental_zen_journal_key_v1_$uid';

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

  Future<SecretKey> _readOrCreate() async {
    final stored = await _secureStorage.read(key: _keyName);
    if (stored != null) return SecretKey(base64Decode(stored));
    final key = await _algorithm.newSecretKey();
    await _secureStorage.write(
      key: _keyName,
      value: base64Encode(await key.extractBytes()),
    );
    return key;
  }
}

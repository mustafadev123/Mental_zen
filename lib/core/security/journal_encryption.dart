import 'dart:convert';

import 'package:cryptography/cryptography.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

class JournalEncryptionService {
  JournalEncryptionService({FlutterSecureStorage? secureStorage})
    : _secureStorage = secureStorage ?? const FlutterSecureStorage();

  final FlutterSecureStorage _secureStorage;
  final AesGcm _algorithm = AesGcm.with256bits();
  static const _keyName = 'mental_zen_account_aes256_key';

  Future<EncryptedJournalBody> encrypt(
    String plaintext, {
    List<int>? additionalData,
  }) async {
    final key = await _loadOrCreateKey();
    final nonce = _algorithm.newNonce();
    final secretBox = await _algorithm.encrypt(
      utf8.encode(plaintext),
      secretKey: key,
      nonce: nonce,
      aad: additionalData ?? const [],
    );

    return EncryptedJournalBody(
      ciphertext: base64Encode(secretBox.cipherText),
      nonce: base64Encode(secretBox.nonce),
      authenticationTag: base64Encode(secretBox.mac.bytes),
      encryptionVersion: 1,
    );
  }

  Future<String> decrypt(EncryptedJournalBody body) async {
    final key = await _loadOrCreateKey();
    final secretBox = SecretBox(
      base64Decode(body.ciphertext),
      nonce: base64Decode(body.nonce),
      mac: Mac(base64Decode(body.authenticationTag)),
    );
    final clear = await _algorithm.decrypt(secretBox, secretKey: key);
    return utf8.decode(clear);
  }

  Future<List<int>> exportKeyBytesForTesting() async {
    final key = await _loadOrCreateKey();
    return key.extractBytes();
  }

  Future<SecretKey> _loadOrCreateKey() async {
    final stored = await _secureStorage.read(key: _keyName);
    if (stored != null) {
      return SecretKey(base64Decode(stored));
    }

    final key = await _algorithm.newSecretKey();
    await _secureStorage.write(
      key: _keyName,
      value: base64Encode(await key.extractBytes()),
    );
    return key;
  }
}

class EncryptedJournalBody {
  const EncryptedJournalBody({
    required this.ciphertext,
    required this.nonce,
    required this.authenticationTag,
    required this.encryptionVersion,
  });

  final String ciphertext;
  final String nonce;
  final String authenticationTag;
  final int encryptionVersion;
}

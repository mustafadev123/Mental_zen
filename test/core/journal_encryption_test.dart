import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mental_zen/core/security/journal_encryption.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('AES-GCM encryption round trip and nonce uniqueness', () async {
    FlutterSecureStorage.setMockInitialValues({});
    final service = JournalEncryptionService();

    final first = await service.encrypt('A private journal entry');
    final second = await service.encrypt('A private journal entry');

    expect(await service.decrypt(first), 'A private journal entry');
    expect(first.nonce, isNot(second.nonce));
  });

  test('AES-GCM authentication tag detects tampering', () async {
    FlutterSecureStorage.setMockInitialValues({});
    final service = JournalEncryptionService();
    final encrypted = await service.encrypt('Original private text');
    final tamperedTag = encrypted.authenticationTag == 'AA==' ? 'AQ==' : 'AA==';
    final tampered = EncryptedJournalBody(
      ciphertext: encrypted.ciphertext,
      nonce: encrypted.nonce,
      authenticationTag: tamperedTag,
      encryptionVersion: encrypted.encryptionVersion,
    );

    expect(() => service.decrypt(tampered), throwsA(isA<Exception>()));
  });

  test('AES-GCM ciphertext differs for repeated plaintext', () async {
    FlutterSecureStorage.setMockInitialValues({});
    final service = JournalEncryptionService();
    final first = await service.encrypt('Repeated plaintext');
    final second = await service.encrypt('Repeated plaintext');
    expect(first.ciphertext, isNot(second.ciphertext));
  });
}

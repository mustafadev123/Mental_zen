import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mental_zen/core/security/journal_encryption.dart';
import 'package:mental_zen/domain/services/text_cipher.dart';

const _context = 'users/alice/entries/e1';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));

  test('AES-GCM round trip with a fresh IV each time', () async {
    final cipher = AesGcmTextCipher(uid: 'alice');
    final first = await cipher.seal('A private entry', context: _context);
    final second = await cipher.seal('A private entry', context: _context);

    expect(await cipher.open(first, context: _context), 'A private entry');
    expect(first.iv, isNot(second.iv));
    expect(first.ciphertext, isNot(second.ciphertext));
  });

  test('tampered ciphertext is rejected', () async {
    final cipher = AesGcmTextCipher(uid: 'alice');
    final sealed = await cipher.seal('Original text', context: _context);
    final flipped = sealed.ciphertext.startsWith('A') ? 'B' : 'A';
    final tampered = SealedText(
      ciphertext: '$flipped${sealed.ciphertext.substring(1)}',
      iv: sealed.iv,
    );

    expect(
      () => cipher.open(tampered, context: _context),
      throwsA(isA<DecryptionException>()),
    );
  });

  test('ciphertext is bound to its document', () async {
    final cipher = AesGcmTextCipher(uid: 'alice');
    final sealed = await cipher.seal('Bound text', context: _context);

    expect(
      () => cipher.open(sealed, context: 'users/alice/entries/other'),
      throwsA(isA<DecryptionException>()),
    );
  });

  test("another account's key cannot decrypt", () async {
    final sealed = await AesGcmTextCipher(uid: 'alice')
        .seal('Alice only', context: _context);

    expect(
      () => AesGcmTextCipher(uid: 'bob').open(sealed, context: _context),
      throwsA(isA<DecryptionException>()),
    );
  });

  test('concurrent first use creates a single key', () async {
    final cipher = AesGcmTextCipher(uid: 'alice');
    final sealed = await Future.wait([
      cipher.seal('one', context: _context),
      cipher.seal('two', context: _context),
    ]);
    final fresh = AesGcmTextCipher(uid: 'alice');
    expect(await fresh.open(sealed[0], context: _context), 'one');
    expect(await fresh.open(sealed[1], context: _context), 'two');
  });
}

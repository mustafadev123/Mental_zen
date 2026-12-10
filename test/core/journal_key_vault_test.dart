import 'package:flutter_test/flutter_test.dart';
import 'package:mental_zen/core/security/journal_encryption.dart';
import 'package:mental_zen/core/security/journal_key_vault.dart';
import 'package:mental_zen/domain/repositories/key_backup_repository.dart';
import 'package:mental_zen/domain/services/key_vault.dart';

class _MemoryKeyStore implements LocalKeyStore {
  List<int>? key;

  @override
  Future<List<int>?> read() async => key;

  @override
  Future<void> write(List<int> value) async => key = [...value];

  @override
  Future<void> delete() async => key = null;
}

class _MemoryBackups implements KeyBackupRepository {
  KeyBackup? stored;
  bool fail = false;

  @override
  Future<KeyBackup?> read() async => stored;

  @override
  Future<void> write(KeyBackup backup) async {
    if (fail) throw Exception('offline');
    stored = backup;
  }
}

// Few rounds and no isolate, so the tests stay fast.
KeyWrapper _wrapper() => KeyWrapper(
  iterations: 1000,
  derive: (passphrase, salt, rounds) async {
    final bytes = [...passphrase.codeUnits, ...salt, rounds];
    return List.generate(32, (i) => (bytes[i % bytes.length] + i) & 0xff);
  },
);

void main() {
  late _MemoryKeyStore phone;
  late _MemoryBackups backups;
  late JournalKeyVault vault;

  setUp(() {
    phone = _MemoryKeyStore();
    backups = _MemoryBackups();
    vault = JournalKeyVault(phone, backups, wrapper: _wrapper());
  });

  test('onboarding creates a key and stores only a wrapped copy', () async {
    await vault.create('correct horse');

    expect(phone.key, hasLength(32));
    final backup = backups.stored!;
    expect(backup.toMap()['kdf'], 'PBKDF2-HMAC-SHA256');
    expect(backup.iterations, 1000);
    expect(backup.wrappedKey, hasLength(64)); // 32-byte key + 16-byte tag
    expect(backup.salt, hasLength(24));
    expect(backup.toMap().values, isNot(contains(phone.key)));
    expect(await vault.status(), KeyStatus.ready);
  });

  test('a new phone restores the same key with the passphrase', () async {
    await vault.create('correct horse');
    final cipher = AesGcmTextCipher(uid: 'u', store: phone);
    final sealed = await cipher.seal('Dear diary', context: 'c');

    final newPhone = _MemoryKeyStore();
    final restored = JournalKeyVault(newPhone, backups, wrapper: _wrapper());
    expect(await restored.status(), KeyStatus.needsRestore);
    await expectLater(
      restored.restore('wrong horse'),
      throwsA(isA<WrongPassphraseException>()),
    );
    expect(newPhone.key, isNull);

    await restored.restore('correct horse');
    expect(newPhone.key, phone.key);
    final reader = AesGcmTextCipher(uid: 'u', store: newPhone);
    expect(await reader.open(sealed, context: 'c'), 'Dear diary');
  });

  test('changing the passphrase keeps the key', () async {
    await vault.create('first passphrase');
    final key = [...phone.key!];
    await vault.setPassphrase('second passphrase');

    final other = JournalKeyVault(
      _MemoryKeyStore(),
      backups,
      wrapper: _wrapper(),
    );
    await expectLater(
      other.restore('first passphrase'),
      throwsA(isA<WrongPassphraseException>()),
    );
    await other.restore('second passphrase');
    expect(phone.key, key);
  });

  test(
    'starting over makes a new key; a failed backup keeps the old one',
    () async {
      await vault.create('forgotten');
      final old = [...phone.key!];

      backups.fail = true;
      await expectLater(vault.startOver('new one'), throwsException);
      expect(phone.key, old);

      backups.fail = false;
      await vault.startOver('new one');
      expect(phone.key, isNot(old));
      expect(await vault.status(), KeyStatus.ready);
    },
  );

  test(
    'older accounts without a backup get a key and are asked to set one',
    () async {
      expect(await vault.status(), KeyStatus.noBackup);
      expect(phone.key, hasLength(32));
      await vault.forgetLocal();
      expect(phone.key, isNull);
    },
  );

  test('real PBKDF2 round trip', () async {
    final wrapper = KeyWrapper(iterations: 2000, derive: deriveInIsolate);
    final key = List.generate(32, (i) => i);
    final backup = await wrapper.wrap(key, 'correct horse');
    expect(await wrapper.unwrap(backup, 'correct horse'), key);
    await expectLater(
      wrapper.unwrap(backup, 'correct hose'),
      throwsA(isA<WrongPassphraseException>()),
    );
  });

  test('passphrase rules', () {
    expect(Passphrase.validate('short'), isNotNull);
    expect(Passphrase.validate('        '), isNotNull);
    expect(Passphrase.validate('long enough'), isNull);
    expect(Passphrase.confirm('a', 'b'), isNotNull);
    expect(Passphrase.confirm('a', 'a'), isNull);
  });
}

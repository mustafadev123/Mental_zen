/// Key recovery (Section 13): the journal key is wrapped with a recovery
/// passphrase (PBKDF2) and only the wrapped key is stored in Firestore, so
/// entries can be restored on a new device. A forgotten passphrase cannot
/// be recovered.
library;

/// Where this device stands with the journal key.
enum KeyStatus {
  /// The key is on this device and backed up with a passphrase.
  ready,

  /// The key is on this device but has no passphrase backup yet (an
  /// account created before key recovery existed).
  noBackup,

  /// A backup exists but this device has no key: ask for the passphrase.
  needsRestore,
}

class WrongPassphraseException implements Exception {
  const WrongPassphraseException();
}

/// The wrapped key as stored in users/{uid}/settings/keyBackup.
class KeyBackup {
  const KeyBackup({
    required this.salt,
    required this.iv,
    required this.wrappedKey,
    required this.iterations,
  });

  /// Base64, 16 bytes.
  final String salt;

  /// Base64, 12 bytes (AES-GCM nonce).
  final String iv;

  /// Base64: the 32-byte key encrypted with AES-GCM, tag appended.
  final String wrappedKey;
  final int iterations;

  static const String kdf = 'PBKDF2-HMAC-SHA256';
  static const String algorithm = 'AES-256-GCM';

  Map<String, Object?> toMap() => {
    'kdf': kdf,
    'algorithm': algorithm,
    'iterations': iterations,
    'salt': salt,
    'iv': iv,
    'wrappedKey': wrappedKey,
  };

  static KeyBackup? fromMap(Map<String, Object?>? map) {
    if (map == null) return null;
    final salt = map['salt'], iv = map['iv'], wrapped = map['wrappedKey'];
    final iterations = map['iterations'];
    if (salt is! String ||
        iv is! String ||
        wrapped is! String ||
        iterations is! int) {
      return null;
    }
    return KeyBackup(
      salt: salt,
      iv: iv,
      wrappedKey: wrapped,
      iterations: iterations,
    );
  }
}

abstract interface class KeyVault {
  Future<KeyStatus> status();

  /// Onboarding: makes sure this device has a key and backs it up.
  Future<void> create(String passphrase);

  /// New device: unwraps the backup. Throws [WrongPassphraseException].
  Future<void> restore(String passphrase);

  /// Wraps this device's key with a new passphrase.
  Future<void> setPassphrase(String passphrase);

  /// Forgotten passphrase: a new key and backup. Entries written with the
  /// old key stay unreadable.
  Future<void> startOver(String passphrase);

  /// Removes the key from this device (after deleting the account).
  Future<void> forgetLocal();
}

abstract final class Passphrase {
  static const int minLength = 8;

  /// An error message, or null when [value] is acceptable.
  static String? validate(String value) {
    if (value.trim().length < minLength) {
      return 'Use at least $minLength characters.';
    }
    return null;
  }

  static String? confirm(String value, String again) =>
      value == again ? null : 'The passphrases don\'t match.';
}

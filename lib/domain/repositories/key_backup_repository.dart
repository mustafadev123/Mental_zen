import '../services/key_vault.dart';

/// users/{uid}/settings/keyBackup: the passphrase-wrapped journal key.
abstract interface class KeyBackupRepository {
  /// Reads from the server when online, so a new device sees the backup.
  Future<KeyBackup?> read();
  Future<void> write(KeyBackup backup);
}

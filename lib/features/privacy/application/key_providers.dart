import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/providers/core_providers.dart';
import '../../../core/providers/repository_providers.dart';
import '../../../core/security/journal_key_vault.dart';
import '../../../data/repositories/firestore_key_backup_repository.dart';
import '../../../domain/services/key_vault.dart';

/// The signed-in user's key vault (local key + passphrase backup).
final keyVaultProvider = Provider<KeyVault>((ref) {
  final uid = ref.watch(currentUidProvider);
  if (uid == null) throw StateError('No signed-in user.');
  return JournalKeyVault(
    SecureStorageKeyStore(uid: uid),
    FirestoreKeyBackupRepository(ref.watch(firestoreProvider), uid: uid),
  );
});

/// Checked before any private screen: a new device restores first.
final keyStatusProvider = FutureProvider<KeyStatus>(
  (ref) => ref.watch(keyVaultProvider).status(),
);

/// After the key on this device changed: reload the cipher and status.
void keyChanged(WidgetRef ref) {
  ref.invalidate(textCipherProvider);
  ref.invalidate(keyStatusProvider);
}

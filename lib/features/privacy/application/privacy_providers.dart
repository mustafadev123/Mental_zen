import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:share_plus/share_plus.dart';

import '../../../core/providers/core_providers.dart';
import '../../../core/providers/repository_providers.dart';
import '../../../core/providers/telemetry_providers.dart';
import '../../../data/repositories/firestore_account_repository.dart';
import '../../../domain/repositories/account_repository.dart';
import '../../../domain/services/data_export.dart';
import '../../../domain/services/telemetry.dart';
import '../../app_lock/application/app_lock_controller.dart';
import '../../auth/application/auth_providers.dart';
import 'key_providers.dart';

final accountRepositoryProvider = Provider<AccountRepository>((ref) {
  final uid = ref.watch(currentUidProvider);
  if (uid == null) throw StateError('No signed-in user.');
  return FirestoreAccountRepository(
    ref.watch(firestoreProvider),
    ref.watch(functionsProvider),
    ref.watch(firebaseAuthProvider),
    uid: uid,
  );
});

/// Hands a finished export to the platform share sheet.
abstract interface class ExportSharer {
  Future<void> share(Uint8List bytes, String fileName);
}

class SharePlusExportSharer implements ExportSharer {
  const SharePlusExportSharer();

  @override
  Future<void> share(Uint8List bytes, String fileName) async {
    await SharePlus.instance.share(
      ShareParams(
        subject: 'Mental Zen export',
        files: [
          XFile.fromData(bytes, mimeType: 'application/json', name: fileName),
        ],
        fileNameOverrides: [fileName],
      ),
    );
  }
}

final exportSharerProvider = Provider<ExportSharer>(
  (ref) => const SharePlusExportSharer(),
);

/// What an export contained, for the confirmation message.
typedef ExportSummary = ({int entries, int checkIns, int unreadable});

/// Builds the JSON on the device (entries and notes decrypted) and opens
/// the share sheet. Safe to repeat.
Future<ExportSummary> exportMyData(WidgetRef ref) async {
  final records = await ref.read(accountRepositoryProvider).exportRecords();
  final checkIns = await ref.read(moodRepositoryProvider).exportAll();
  final entries = await ref.read(journalRepositoryProvider).watchAll().first;
  final now = ref.read(clockProvider).now();
  final export = DataExport.build(
    exportedAt: now,
    records: records,
    checkIns: checkIns,
    entries: entries,
  );
  await ref
      .read(exportSharerProvider)
      .share(
        Uint8List.fromList(utf8.encode(DataExport.encode(export))),
        DataExport.fileName(now),
      );
  ref.read(analyticsProvider).log(AppEvent.dataExported);
  return (
    entries: entries.length,
    checkIns: checkIns.length,
    unreadable: entries.where((e) => !e.canDecrypt).length,
  );
}

/// "Delete all data": everything in Firestore and the Auth account, then
/// this device's key and app lock. The user ends up signed out.
Future<void> deleteAllMyData(WidgetRef ref) async {
  final uid = ref.read(currentUidProvider);
  final vault = ref.read(keyVaultProvider);
  final lockStore = ref.read(appLockStoreProvider);
  await ref.read(accountRepositoryProvider).deleteAll();
  ref.read(analyticsProvider).log(AppEvent.accountDeleted);
  // The account is gone; local leftovers are best-effort.
  try {
    await vault.forgetLocal();
    if (uid != null) await lockStore.clear(uid);
  } catch (_) {}
  try {
    await ref.read(authRepositoryProvider).signOut();
  } catch (_) {}
}

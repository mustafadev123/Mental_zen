import 'dart:async';

import '../../domain/repositories/save_outcome.dart';

/// Firestore applies a write to the local cache immediately, but its future
/// completes only when the server confirms. Offline that never happens, so
/// wait briefly: confirmed → synced; still pending → saved offline, and
/// Firestore syncs it once when the connection returns. A rejection that
/// arrives within the grace period is rethrown so the caller can offer
/// Retry.
Future<SaveOutcome> awaitWrite(
  Future<void> write, {
  Duration grace = const Duration(seconds: 2),
}) async {
  try {
    await write.timeout(grace);
    return SaveOutcome.synced;
  } on TimeoutException {
    write.ignore();
    return SaveOutcome.pendingSync;
  }
}

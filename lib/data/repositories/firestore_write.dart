import 'dart:async';

import '../../domain/repositories/save_outcome.dart';

/// Firestore applies a write to the local cache immediately, but its future
/// completes only when the server confirms. Offline that never happens, so
/// wait briefly: confirmed → synced; still pending → saved offline, and
/// Firestore syncs it once when the connection returns. A rejection that
/// arrives within the grace period is rethrown so the caller can offer
/// Retry; one that arrives later goes to [onLateError], if given.
Future<SaveOutcome> awaitWrite(
  Future<void> write, {
  Duration grace = const Duration(seconds: 2),
  void Function(Object error)? onLateError,
}) async {
  try {
    await write.timeout(grace);
    return SaveOutcome.synced;
  } on TimeoutException {
    if (onLateError == null) {
      write.ignore();
    } else {
      unawaited(write.then((_) {}, onError: onLateError));
    }
    return SaveOutcome.pendingSync;
  }
}

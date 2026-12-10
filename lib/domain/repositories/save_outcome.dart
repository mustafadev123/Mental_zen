/// Result of a write that may complete offline.
enum SaveOutcome {
  /// Confirmed by the server.
  synced,

  /// Saved in the offline cache; Firestore syncs it once when back online.
  pendingSync,
}

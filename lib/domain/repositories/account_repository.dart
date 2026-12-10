/// Everything under users/{uid} at once: export and "Delete all my data".
abstract interface class AccountRepository {
  /// The documents that are not encrypted, as JSON-safe maps: profile,
  /// insights, saved resources, reminder settings (without device tokens)
  /// and the reminder log. Entries and check-ins come decrypted from their
  /// own repositories; the wrapped key backup is never exported.
  Future<Map<String, Object?>> exportRecords();

  /// Deletes every document and the Auth account. Safe to repeat after a
  /// partial failure. Throws [RecentLoginRequired] when the account can only
  /// be deleted after signing in again.
  Future<void> deleteAll();
}

class RecentLoginRequired implements Exception {
  const RecentLoginRequired();
}

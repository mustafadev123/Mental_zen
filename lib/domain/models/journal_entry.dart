/// A decrypted journal entry. The body is encrypted on the device before it
/// is stored; [body] is null when it cannot be decrypted here (for example a
/// new device without the recovered key).
class JournalEntry {
  const JournalEntry({
    required this.id,
    required this.body,
    required this.tags,
    required this.localDate,
    required this.version,
    this.createdAt,
    this.updatedAt,
    this.moodRef,
    this.syncPending = false,
  });

  final String id;
  final String? body;
  final List<String> tags;

  /// Local calendar day (yyyy-MM-dd) the entry belongs to.
  final String localDate;

  /// Increments on every save; used for conflict detection.
  final int version;
  final DateTime? createdAt;
  final DateTime? updatedAt;

  /// Local date of the mood check-in this entry refers to, if any.
  final String? moodRef;

  /// True while the latest change exists only in the offline cache.
  final bool syncPending;

  bool get canDecrypt => body != null;
}

/// The editable part of an entry, passed to the repository on save.
class JournalDraft {
  const JournalDraft({
    required this.body,
    required this.localDate,
    this.tags = const [],
    this.moodRef,
  });

  final String body;
  final String localDate;
  final List<String> tags;
  final String? moodRef;
}

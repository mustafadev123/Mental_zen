import '../models/journal_entry.dart';
import 'save_outcome.dart';

abstract interface class JournalRepository {
  /// All entries, newest local day first.
  Stream<List<JournalEntry>> watchAll();

  /// One entry, or null once it is deleted.
  Stream<JournalEntry?> watch(String id);

  /// Generates the id locally so the entry can be created offline.
  String newId();

  /// Creates entry [id] at version 1.
  Future<SaveOutcome> create(String id, JournalDraft draft);

  /// Saves a new version; [version] is the version being written (previous
  /// version + 1). Throws [JournalConflict] when the stored entry has moved
  /// on (edited or deleted elsewhere). If an offline save is rejected for
  /// that reason later, the repository keeps the text as a recovered-draft
  /// copy itself.
  Future<SaveOutcome> update(
    String id,
    JournalDraft draft, {
    required int version,
  });

  Future<void> delete(String id);
}

/// The entry changed since the editor loaded it. [current] is the newest
/// stored version, or null if it was deleted.
class JournalConflict implements Exception {
  const JournalConflict(this.current);

  final JournalEntry? current;

  @override
  String toString() => 'JournalConflict(current: ${current?.version})';
}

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
  /// version + 1).
  Future<SaveOutcome> update(
    String id,
    JournalDraft draft, {
    required int version,
  });

  Future<void> delete(String id);
}

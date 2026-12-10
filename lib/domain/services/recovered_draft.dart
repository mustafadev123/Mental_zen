import 'package:intl/intl.dart';

import '../models/journal_entry.dart';

/// Conflict policy (Section 5): the newest stored version is kept, and the
/// losing text is saved as a separate entry marked as a recovered draft.
abstract final class RecoveredDraft {
  static const String marker = 'Recovered draft';

  /// A copy of [draft] whose body starts with a dated marker line.
  static JournalDraft from(JournalDraft draft, DateTime at) {
    final when = DateFormat('MMM d, h:mm a').format(at);
    return JournalDraft(
      body: '$marker · $when\n\n${draft.body}',
      localDate: draft.localDate,
      tags: draft.tags,
      moodRef: draft.moodRef,
    );
  }

  static bool isRecovered(JournalEntry entry) =>
      entry.body?.startsWith(marker) ?? false;
}

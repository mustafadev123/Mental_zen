import '../models/journal_entry.dart';
import 'mood_validator.dart';
import 'tag_rules.dart';

/// Client-side check that mirrors firestore.rules for entries/{entryId}.
abstract final class JournalValidator {
  static const int maxBodyLength = 10000;

  static String? validate(JournalDraft draft, {DateTime? today}) {
    if (draft.body.trim().isEmpty) return 'Write something before saving.';
    if (draft.body.length > maxBodyLength) {
      return 'Entries can be up to $maxBodyLength characters.';
    }
    final tagError = TagRules.validate(draft.tags);
    if (tagError != null) return tagError;
    if (!MoodValidator.isDateId(draft.localDate)) {
      return 'Local date must use yyyy-MM-dd format.';
    }
    if (today != null &&
        draft.localDate.compareTo(MoodValidator.dateId(today)) > 0) {
      return 'An entry cannot be dated in the future.';
    }
    final moodRef = draft.moodRef;
    if (moodRef != null && moodRef != draft.localDate) {
      return 'An entry can only reference the check-in for its own day.';
    }
    return null;
  }
}

import '../models/mood_check_in.dart';
import 'tag_rules.dart';

/// Client-side check that mirrors firestore.rules for moods/{yyyy-MM-dd}.
abstract final class MoodValidator {
  static const int maxNoteLength = 280;

  static String? validate(MoodCheckIn checkIn, {DateTime? today}) {
    if (checkIn.score < 1 || checkIn.score > 5) {
      return 'Mood score must be between 1 and 5.';
    }
    final tagError = TagRules.validate(checkIn.tags);
    if (tagError != null) return tagError;
    if (checkIn.note != null && checkIn.note!.length > maxNoteLength) {
      return 'Mood note must be $maxNoteLength characters or fewer.';
    }
    if (!isDateId(checkIn.localDate)) {
      return 'Local date must use yyyy-MM-dd format.';
    }
    if (today != null && checkIn.localDate.compareTo(dateId(today)) > 0) {
      return 'A check-in cannot be dated in the future.';
    }
    if (checkIn.timezone.isEmpty) return 'Timezone is required.';
    return null;
  }

  static bool isDateId(String value) {
    if (!RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(value)) return false;
    final parsed = DateTime.tryParse(value);
    return parsed != null && dateId(parsed) == value;
  }

  /// yyyy-MM-dd for the local calendar day of [localDate].
  static String dateId(DateTime localDate) {
    final year = localDate.year.toString().padLeft(4, '0');
    final month = localDate.month.toString().padLeft(2, '0');
    final day = localDate.day.toString().padLeft(2, '0');
    return '$year-$month-$day';
  }
}

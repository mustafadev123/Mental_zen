import '../models/mood_check_in.dart';

abstract final class MoodValidator {
  static String? validate(MoodCheckIn checkIn) {
    if (checkIn.score < 1 || checkIn.score > 5) {
      return 'Mood score must be between 1 and 5.';
    }
    if (checkIn.tags.length > 5) {
      return 'Select no more than five mood tags.';
    }
    if (checkIn.note != null && checkIn.note!.length > 280) {
      return 'Mood note must be 280 characters or fewer.';
    }
    if (!RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(checkIn.localDate)) {
      return 'Local date must use yyyy-MM-dd format.';
    }
    return null;
  }

  static String dateId(DateTime localDate) {
    final year = localDate.year.toString().padLeft(4, '0');
    final month = localDate.month.toString().padLeft(2, '0');
    final day = localDate.day.toString().padLeft(2, '0');
    return '$year-$month-$day';
  }
}

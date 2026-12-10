import '../models/mood_check_in.dart';
import 'mood_validator.dart';

/// Consecutive local days with a check-in, ending today. If today has no
/// check-in yet the streak still counts up to yesterday, so it is not lost
/// before the user has had a chance to check in.
abstract final class Streak {
  static int current(Iterable<MoodCheckIn> checkIns, DateTime today) {
    final days = {for (final c in checkIns) c.localDate};
    var day = DateTime(today.year, today.month, today.day);
    if (!days.contains(MoodValidator.dateId(day))) {
      day = DateTime(day.year, day.month, day.day - 1);
    }
    var count = 0;
    while (days.contains(MoodValidator.dateId(day))) {
      count++;
      day = DateTime(day.year, day.month, day.day - 1);
    }
    return count;
  }
}

import '../models/mood_check_in.dart';
import 'save_outcome.dart';

abstract interface class MoodRepository {
  /// The check-in for one local day, or null. Emits again on every change.
  Stream<MoodCheckIn?> watchDay(String localDate);

  /// Check-ins with [fromDate] ≤ localDate ≤ [toDate], oldest first.
  Stream<List<MoodCheckIn>> watchRange(String fromDate, String toDate);

  /// Creates or replaces the single check-in for its local day.
  Future<SaveOutcome> save(MoodCheckIn checkIn);

  Future<void> delete(String localDate);

  /// Every check-in with its note decrypted (for the data export), oldest
  /// first. Notes that cannot be decrypted here are left out.
  Future<List<MoodCheckIn>> exportAll();
}

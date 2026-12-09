import '../models/mood_check_in.dart';

abstract interface class MoodRepository {
  Future<MoodCheckIn?> getByDate(String localDate);
  Future<List<MoodCheckIn>> getRecent(int days);
  Future<void> save(MoodCheckIn checkIn);
  Future<void> delete(String localDate);
}

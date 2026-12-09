import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../../domain/models/mood_check_in.dart';
import '../../domain/repositories/mood_repository.dart';

class SharedPreferencesMoodRepository implements MoodRepository {
  SharedPreferencesMoodRepository(this.preferences);

  final SharedPreferencesAsync preferences;
  static const _keyPrefix = 'mental_zen_mood_';

  @override
  Future<void> delete(String localDate) =>
      preferences.remove('$_keyPrefix$localDate');

  @override
  Future<MoodCheckIn?> getByDate(String localDate) async {
    final raw = await preferences.getString('$_keyPrefix$localDate');
    if (raw == null) return null;
    return MoodCheckIn.fromJson(jsonDecode(raw) as Map<String, Object?>);
  }

  @override
  Future<List<MoodCheckIn>> getRecent(int days) async {
    final keys = await preferences.getKeys();
    final moodKeys = keys.where((key) => key.startsWith(_keyPrefix)).toList()
      ..sort((a, b) => b.compareTo(a));
    final results = <MoodCheckIn>[];

    for (final key in moodKeys.take(days)) {
      final raw = await preferences.getString(key);
      if (raw != null) {
        results.add(
          MoodCheckIn.fromJson(jsonDecode(raw) as Map<String, Object?>),
        );
      }
    }
    return results;
  }

  @override
  Future<void> save(MoodCheckIn checkIn) => preferences.setString(
    '$_keyPrefix${checkIn.localDate}',
    jsonEncode(checkIn.toJson()),
  );
}

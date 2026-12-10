import '../models/reminder_settings.dart';
import 'save_outcome.dart';

/// users/{uid}/settings/reminders and the scheduler's read-only log.
abstract interface class ReminderRepository {
  /// Null until the settings document exists.
  Stream<ReminderSettings?> watchSettings();

  /// Saves the user-editable fields; keeps registered devices.
  Future<SaveOutcome> save(ReminderSettings settings);

  /// Resumes after an auto-pause (server-stamped).
  Future<SaveOutcome> resume(ReminderSettings settings);

  /// Registers this device's push token (at most 5 kept, newest last).
  Future<SaveOutcome> addToken(ReminderSettings settings, String token);

  /// Newest first.
  Stream<List<ReminderEvent>> watchLog({int limit = 30});
}

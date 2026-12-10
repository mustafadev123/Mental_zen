/// Analytics and crash reporting (Section 13): Analytics gets feature
/// events only, never parameters, and crash reports never carry entry text.
library;

/// The only events the app logs. No parameters, ids, scores or text.
enum AppEvent {
  moodCheckInSaved('mood_check_in_saved'),
  journalEntryCreated('journal_entry_created'),
  promptFeedbackGiven('prompt_feedback_given'),
  wellnessModelRequested('wellness_model_requested'),
  resourceOpened('resource_opened'),
  remindersUpdated('reminders_updated'),
  dataExported('data_exported'),
  accountDeleted('account_deleted');

  const AppEvent(this.id);

  /// Firebase Analytics event name.
  final String id;
}

abstract interface class AppAnalytics {
  Future<void> log(AppEvent event);
}

abstract interface class CrashReporter {
  Future<void> record(Object error, StackTrace? stack, {bool fatal = false});
}

/// Does nothing: the emulator build, tests, and users who are not on the
/// production build.
class NoAnalytics implements AppAnalytics {
  const NoAnalytics();

  @override
  Future<void> log(AppEvent event) async {}
}

class NoCrashReporter implements CrashReporter {
  const NoCrashReporter();

  @override
  Future<void> record(
    Object error,
    StackTrace? stack, {
    bool fatal = false,
  }) async {}
}

/// What a crash report may say about an error: its type, never its message
/// (messages can quote user input such as entry text or an email).
class ScrubbedError implements Exception {
  ScrubbedError(Object error) : type = error.runtimeType.toString();

  final String type;

  @override
  String toString() => '$type (message removed)';
}

import '../models/reminder_settings.dart';

/// Reminder rules shared with the scheduler (functions/src/reminders/
/// policy.ts). The server decides; the app validates settings before saving
/// and explains each logged decision.
abstract final class ReminderPolicy {
  static const int dailyCapMax = 2;
  static const int maxTimes = 2;
  static const int pauseAfterIgnored = 3;

  /// Inside quiet hours. A window may cross midnight; the end minute is not
  /// quiet; equal ends mean no quiet hours.
  static bool isQuiet(ClockTime time, ClockTime start, ClockTime end) {
    final t = time.minutes;
    final s = start.minutes;
    final e = end.minutes;
    if (s == e) return false;
    return s < e ? t >= s && t < e : t >= s || t < e;
  }

  /// Problems that stop the settings being saved; empty when valid.
  static List<String> validate(ReminderSettings settings) {
    final errors = <String>[];
    if (settings.times.isEmpty) {
      errors.add('Add a reminder time.');
    } else if (settings.times.length > maxTimes) {
      errors.add('Choose at most $maxTimes reminder times.');
    }
    if (settings.times.toSet().length != settings.times.length) {
      errors.add('The two reminder times must be different.');
    }
    if (settings.days.isEmpty) errors.add('Pick at least one day.');
    if (settings.quietStart == settings.quietEnd) {
      errors.add('Quiet hours need different start and end times.');
    }
    for (final time in settings.times) {
      if (isQuiet(time, settings.quietStart, settings.quietEnd)) {
        errors.add('${time.label} falls inside your quiet hours.');
      }
    }
    if (settings.dailyCap < 1 || settings.dailyCap > dailyCapMax) {
      errors.add('The daily limit is 1 or 2 reminders.');
    }
    return errors;
  }

  /// Auto-paused: the newest log event was a pause the user has not
  /// resumed from since.
  static bool isPaused(List<ReminderEvent> newestFirst, DateTime? resumedAt) {
    final latest = newestFirst.firstOrNull;
    if (latest == null || latest.reason != SuppressionReason.paused) {
      return false;
    }
    final at = latest.createdAt;
    return resumedAt == null || at == null || at.isAfter(resumedAt);
  }

  /// "Why did I get this?" One plain sentence per send or suppression.
  static String explain(ReminderEvent event) {
    final at = event.time.label;
    return switch (event.reason) {
      null =>
        'Sent at $at because you asked for a reminder for '
            '${event.goal.phrase} at that time. It was reminder '
            '${event.sentToday} of ${event.dailyCap} allowed that day.',
      SuppressionReason.quietHours =>
        'Not sent: $at is inside your quiet hours '
            '(${event.quietStart.label} to ${event.quietEnd.label}).',
      SuppressionReason.cap =>
        'Not sent: you had already received ${event.dailyCap} '
            '${event.dailyCap == 1 ? 'reminder' : 'reminders'} that day, '
            'your daily limit.',
      SuppressionReason.goalMet =>
        'Not sent: you had already done ${event.goal.phrase} that day.',
      SuppressionReason.paused =>
        'Not sent: reminders paused after ${event.ignoredInARow} in a row '
            'went unanswered. Resume them whenever you like.',
      SuppressionReason.noDevice =>
        'Not sent: no device was registered for notifications. Open '
            'Reminders on your phone to reconnect it.',
    };
  }
}

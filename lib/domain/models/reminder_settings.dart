/// What a reminder nudges toward.
enum ReminderGoal {
  checkIn('check_in', 'Mood check-in', 'a mood check-in'),
  journal('journal', 'Journal entry', 'a journal entry'),
  reflect('reflect', 'Reflective prompt', 'today\'s reflective prompt');

  const ReminderGoal(this.id, this.label, this.phrase);

  final String id;
  final String label;

  /// Used inside sentences: "You asked for a reminder for a mood check-in".
  final String phrase;

  static ReminderGoal fromId(Object? id) =>
      values.where((g) => g.id == id).firstOrNull ?? checkIn;
}

/// A wall-clock time of day, stored as "HH:mm".
class ClockTime implements Comparable<ClockTime> {
  const ClockTime(this.hour, this.minute)
    : assert(hour >= 0 && hour < 24),
      assert(minute >= 0 && minute < 60);

  final int hour;
  final int minute;

  int get minutes => hour * 60 + minute;

  static final _pattern = RegExp(r'^([01][0-9]|2[0-3]):([0-5][0-9])$');

  static ClockTime? tryParse(Object? value) {
    if (value is! String) return null;
    final match = _pattern.firstMatch(value);
    if (match == null) return null;
    return ClockTime(int.parse(match[1]!), int.parse(match[2]!));
  }

  /// "21:30", as stored.
  String get id =>
      '${hour.toString().padLeft(2, '0')}:${minute.toString().padLeft(2, '0')}';

  /// "9:30 PM", for people.
  String get label {
    final h = hour % 12 == 0 ? 12 : hour % 12;
    return '$h:${minute.toString().padLeft(2, '0')} '
        '${hour < 12 ? 'AM' : 'PM'}';
  }

  @override
  int compareTo(ClockTime other) => minutes.compareTo(other.minutes);

  @override
  bool operator ==(Object other) =>
      other is ClockTime && other.hour == hour && other.minute == minute;

  @override
  int get hashCode => Object.hash(hour, minute);

  @override
  String toString() => id;
}

/// users/{uid}/settings/reminders (Section 8). Off by default.
class ReminderSettings {
  const ReminderSettings({
    required this.enabled,
    required this.goal,
    required this.times,
    required this.days,
    required this.quietStart,
    required this.quietEnd,
    required this.dailyCap,
    required this.timezone,
    this.tokens = const [],
    this.resumedAt,
  });

  /// Defaults: one evening check-in reminder every day, quiet 22:00-07:00.
  factory ReminderSettings.defaults({
    required String timezone,
    bool enabled = false,
  }) => ReminderSettings(
    enabled: enabled,
    goal: ReminderGoal.checkIn,
    times: const [ClockTime(20, 0)],
    days: const {1, 2, 3, 4, 5, 6, 7},
    quietStart: const ClockTime(22, 0),
    quietEnd: const ClockTime(7, 0),
    dailyCap: 1,
    timezone: timezone,
  );

  final bool enabled;
  final ReminderGoal goal;

  /// One or two local times.
  final List<ClockTime> times;

  /// ISO weekdays, 1 = Monday ... 7 = Sunday.
  final Set<int> days;
  final ClockTime quietStart;
  final ClockTime quietEnd;

  /// 1 or 2.
  final int dailyCap;
  final String timezone;

  /// FCM tokens of this user's devices (written by the app, pruned by the
  /// scheduler).
  final List<String> tokens;

  /// When the user last resumed after an auto-pause.
  final DateTime? resumedAt;

  ReminderSettings copyWith({
    bool? enabled,
    ReminderGoal? goal,
    List<ClockTime>? times,
    Set<int>? days,
    ClockTime? quietStart,
    ClockTime? quietEnd,
    int? dailyCap,
    String? timezone,
  }) => ReminderSettings(
    enabled: enabled ?? this.enabled,
    goal: goal ?? this.goal,
    times: times ?? this.times,
    days: days ?? this.days,
    quietStart: quietStart ?? this.quietStart,
    quietEnd: quietEnd ?? this.quietEnd,
    dailyCap: dailyCap ?? this.dailyCap,
    timezone: timezone ?? this.timezone,
    tokens: tokens,
    resumedAt: resumedAt,
  );

  /// The user-editable fields. Tokens and resumedAt are written separately
  /// so saving never drops a device or a resume.
  Map<String, Object?> toMap() {
    final sorted = [...times]..sort();
    return {
      'enabled': enabled,
      'goal': goal.id,
      'times': [for (final t in sorted) t.id],
      'days': [...days]..sort(),
      'quietStart': quietStart.id,
      'quietEnd': quietEnd.id,
      'dailyCap': dailyCap,
      'timezone': timezone,
    };
  }

  /// Missing or malformed fields fall back to the defaults.
  factory ReminderSettings.fromMap(
    Map<String, Object?>? map, {
    required String fallbackTimezone,
    DateTime? resumedAt,
  }) {
    final defaults = ReminderSettings.defaults(timezone: fallbackTimezone);
    if (map == null) return defaults;
    final times = <ClockTime>{
      for (final t in (map['times'] as List<Object?>? ?? const []))
        ?ClockTime.tryParse(t),
    }.take(2).toList();
    final days = {
      for (final d in (map['days'] as List<Object?>? ?? const []))
        if (d is int && d >= 1 && d <= 7) d,
    };
    final cap = map['dailyCap'];
    final timezone = map['timezone'];
    return ReminderSettings(
      enabled: map['enabled'] == true,
      goal: ReminderGoal.fromId(map['goal']),
      times: times.isEmpty ? defaults.times : times,
      days: days.isEmpty ? defaults.days : days,
      quietStart: ClockTime.tryParse(map['quietStart']) ?? defaults.quietStart,
      quietEnd: ClockTime.tryParse(map['quietEnd']) ?? defaults.quietEnd,
      dailyCap: cap is int && cap >= 1 && cap <= 2 ? cap : defaults.dailyCap,
      timezone: timezone is String && timezone.isNotEmpty
          ? timezone
          : fallbackTimezone,
      tokens: [
        for (final t in (map['tokens'] as List<Object?>? ?? const []))
          if (t is String) t,
      ],
      resumedAt: resumedAt,
    );
  }
}

enum ReminderAction { sent, suppressed }

/// Why a reminder was not sent.
enum SuppressionReason {
  paused('paused'),
  quietHours('quiet_hours'),
  goalMet('goal_met'),
  cap('cap'),
  noDevice('no_device');

  const SuppressionReason(this.id);

  final String id;

  static SuppressionReason? fromId(Object? id) =>
      values.where((r) => r.id == id).firstOrNull;
}

/// users/{uid}/reminderLog/{logId}, written only by the scheduler.
class ReminderEvent {
  const ReminderEvent({
    required this.id,
    required this.localDate,
    required this.time,
    required this.goal,
    required this.action,
    required this.reason,
    required this.sentToday,
    required this.dailyCap,
    required this.quietStart,
    required this.quietEnd,
    required this.ignoredInARow,
    this.createdAt,
  });

  final String id;
  final String localDate;
  final ClockTime time;
  final ReminderGoal goal;
  final ReminderAction action;
  final SuppressionReason? reason;
  final int sentToday;
  final int dailyCap;
  final ClockTime quietStart;
  final ClockTime quietEnd;
  final int ignoredInARow;
  final DateTime? createdAt;

  /// Null if the document is not a usable log event.
  static ReminderEvent? fromMap(
    String id,
    Map<String, Object?> map, {
    DateTime? createdAt,
  }) {
    final time = ClockTime.tryParse(map['time']);
    final localDate = map['localDate'];
    final action = switch (map['action']) {
      'sent' => ReminderAction.sent,
      'suppressed' => ReminderAction.suppressed,
      _ => null,
    };
    if (time == null || localDate is! String || action == null) return null;
    final reason = SuppressionReason.fromId(map['reason']);
    if (action == ReminderAction.suppressed && reason == null) return null;
    int number(String key) => map[key] is int ? map[key]! as int : 0;
    return ReminderEvent(
      id: id,
      localDate: localDate,
      time: time,
      goal: ReminderGoal.fromId(map['goal']),
      action: action,
      reason: action == ReminderAction.sent ? null : reason,
      sentToday: number('sentToday'),
      dailyCap: number('dailyCap'),
      quietStart: ClockTime.tryParse(map['quietStart']) ?? time,
      quietEnd: ClockTime.tryParse(map['quietEnd']) ?? time,
      ignoredInARow: number('ignoredInARow'),
      createdAt: createdAt,
    );
  }
}

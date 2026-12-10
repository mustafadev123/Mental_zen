import 'package:flutter_test/flutter_test.dart';
import 'package:mental_zen/domain/models/reminder_settings.dart';
import 'package:mental_zen/domain/services/reminder_policy.dart';

ReminderEvent _event({
  ReminderAction action = ReminderAction.suppressed,
  SuppressionReason? reason,
  DateTime? createdAt,
  int sentToday = 0,
  int dailyCap = 2,
  int ignored = 0,
  ReminderGoal goal = ReminderGoal.checkIn,
}) => ReminderEvent(
  id: '2026-12-09_2130',
  localDate: '2026-12-09',
  time: const ClockTime(21, 30),
  goal: goal,
  action: action,
  reason: reason,
  sentToday: sentToday,
  dailyCap: dailyCap,
  quietStart: const ClockTime(22, 0),
  quietEnd: const ClockTime(7, 0),
  ignoredInARow: ignored,
  createdAt: createdAt,
);

void main() {
  const late = ClockTime(22, 0);
  const early = ClockTime(7, 0);

  group('quiet hours (same rule as the scheduler)', () {
    test('a window crossing midnight', () {
      expect(ReminderPolicy.isQuiet(const ClockTime(23, 0), late, early), true);
      expect(ReminderPolicy.isQuiet(const ClockTime(0, 0), late, early), true);
      expect(ReminderPolicy.isQuiet(const ClockTime(6, 59), late, early), true);
      expect(ReminderPolicy.isQuiet(early, late, early), isFalse);
      expect(
        ReminderPolicy.isQuiet(const ClockTime(15, 0), late, early),
        false,
      );
    });

    test('a daytime window and equal ends', () {
      const noon = ClockTime(12, 0);
      const two = ClockTime(14, 0);
      expect(ReminderPolicy.isQuiet(const ClockTime(13, 0), noon, two), true);
      expect(ReminderPolicy.isQuiet(two, noon, two), isFalse);
      expect(ReminderPolicy.isQuiet(noon, noon, noon), isFalse);
    });
  });

  group('validate', () {
    final valid = ReminderSettings.defaults(timezone: 'UTC', enabled: true);

    test('defaults are valid', () {
      expect(ReminderPolicy.validate(valid), isEmpty);
    });

    test('a time inside quiet hours is named', () {
      expect(
        ReminderPolicy.validate(
          valid.copyWith(times: [const ClockTime(23, 15)]),
        ),
        ['11:15 PM falls inside your quiet hours.'],
      );
    });

    test('times, days, quiet hours and cap', () {
      expect(ReminderPolicy.validate(valid.copyWith(times: [])), [
        'Add a reminder time.',
      ]);
      expect(
        ReminderPolicy.validate(
          valid.copyWith(
            times: const [ClockTime(9, 0), ClockTime(12, 0), ClockTime(18, 0)],
          ),
        ),
        ['Choose at most 2 reminder times.'],
      );
      expect(
        ReminderPolicy.validate(
          valid.copyWith(times: const [ClockTime(9, 0), ClockTime(9, 0)]),
        ),
        ['The two reminder times must be different.'],
      );
      expect(ReminderPolicy.validate(valid.copyWith(days: {})), [
        'Pick at least one day.',
      ]);
      expect(ReminderPolicy.validate(valid.copyWith(quietEnd: late)), [
        'Quiet hours need different start and end times.',
      ]);
      expect(ReminderPolicy.validate(valid.copyWith(dailyCap: 3)), [
        'The daily limit is 1 or 2 reminders.',
      ]);
    });
  });

  group('isPaused', () {
    final pausedAt = DateTime.utc(2026, 12, 9, 14);

    test('the latest event being a pause means paused', () {
      final log = [
        _event(reason: SuppressionReason.paused, createdAt: pausedAt),
      ];
      expect(ReminderPolicy.isPaused(log, null), isTrue);
      expect(
        ReminderPolicy.isPaused(log, pausedAt.add(const Duration(hours: 1))),
        isFalse,
      );
      expect(ReminderPolicy.isPaused(const [], null), isFalse);
      expect(
        ReminderPolicy.isPaused([
          _event(action: ReminderAction.sent, createdAt: pausedAt),
        ], null),
        isFalse,
      );
    });
  });

  group('explain', () {
    test('a send names the goal, time and count', () {
      expect(
        ReminderPolicy.explain(
          _event(action: ReminderAction.sent, sentToday: 1),
        ),
        'Sent at 9:30 PM because you asked for a reminder for a mood '
        'check-in at that time. It was reminder 1 of 2 allowed that day.',
      );
    });

    test('every suppression explains itself', () {
      expect(
        ReminderPolicy.explain(_event(reason: SuppressionReason.quietHours)),
        'Not sent: 9:30 PM is inside your quiet hours (10:00 PM to 7:00 AM).',
      );
      expect(
        ReminderPolicy.explain(
          _event(reason: SuppressionReason.cap, dailyCap: 1),
        ),
        'Not sent: you had already received 1 reminder that day, your daily '
        'limit.',
      );
      expect(
        ReminderPolicy.explain(
          _event(reason: SuppressionReason.goalMet, goal: ReminderGoal.journal),
        ),
        'Not sent: you had already done a journal entry that day.',
      );
      expect(
        ReminderPolicy.explain(
          _event(reason: SuppressionReason.paused, ignored: 3),
        ),
        contains('paused after 3 in a row went unanswered'),
      );
      expect(
        ReminderPolicy.explain(_event(reason: SuppressionReason.noDevice)),
        contains('no device was registered'),
      );
    });
  });

  group('models', () {
    test('settings round-trip and sort times', () {
      final settings = ReminderSettings.defaults(timezone: 'Asia/Kolkata')
          .copyWith(
            enabled: true,
            goal: ReminderGoal.reflect,
            times: const [ClockTime(20, 0), ClockTime(8, 5)],
            days: {5, 1},
            dailyCap: 2,
          );
      final map = settings.toMap();
      expect(map['times'], ['08:05', '20:00']);
      expect(map['days'], [1, 5]);
      expect(map['goal'], 'reflect');
      final back = ReminderSettings.fromMap(map, fallbackTimezone: 'UTC');
      expect(back.toMap(), map);
    });

    test('malformed stored settings fall back to defaults', () {
      final settings = ReminderSettings.fromMap({
        'enabled': true,
        'times': ['25:00', 'x'],
        'days': [0, 9],
        'dailyCap': 7,
        'goal': 'streak',
      }, fallbackTimezone: 'UTC');
      expect(settings.times, [const ClockTime(20, 0)]);
      expect(settings.days, {1, 2, 3, 4, 5, 6, 7});
      expect(settings.dailyCap, 1);
      expect(settings.goal, ReminderGoal.checkIn);
      expect(settings.timezone, 'UTC');
    });

    test('log events need a valid action and reason', () {
      expect(
        ReminderEvent.fromMap('a', {
          'localDate': '2026-12-09',
          'time': '09:00',
          'action': 'suppressed',
          'reason': 'quiet_hours',
        })?.reason,
        SuppressionReason.quietHours,
      );
      expect(
        ReminderEvent.fromMap('b', {
          'localDate': '2026-12-09',
          'time': '09:00',
          'action': 'suppressed',
        }),
        isNull,
      );
      expect(
        ReminderEvent.fromMap('c', {'localDate': '2026-12-09', 'time': '9'}),
        isNull,
      );
    });

    test('clock labels', () {
      expect(const ClockTime(0, 5).label, '12:05 AM');
      expect(const ClockTime(12, 0).label, '12:00 PM');
      expect(const ClockTime(21, 30).id, '21:30');
      expect(ClockTime.tryParse('07:45'), const ClockTime(7, 45));
      expect(ClockTime.tryParse('7:45'), isNull);
    });
  });
}

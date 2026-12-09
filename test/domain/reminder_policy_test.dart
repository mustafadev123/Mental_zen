import 'package:flutter_test/flutter_test.dart';
import 'package:mental_zen/domain/services/reminder_policy.dart';

void main() {
  const policy = ReminderPolicy();

  test('quiet hours cross midnight', () {
    expect(
      policy.isQuietHour(
        localTime: DateTime(2026, 12, 9, 23),
        quietStartHour: 22,
        quietEndHour: 7,
      ),
      isTrue,
    );
    expect(
      policy.isQuietHour(
        localTime: DateTime(2026, 12, 9, 12),
        quietStartHour: 22,
        quietEndHour: 7,
      ),
      isFalse,
    );
  });

  test('daily cap allows at most two reminders', () {
    expect(policy.canScheduleDaily(alreadyScheduledToday: 1), isTrue);
    expect(policy.canScheduleDaily(alreadyScheduledToday: 2), isFalse);
  });

  test('three ignored reminders pauses delivery', () {
    expect(policy.shouldPause(ignoredCount: 2), isFalse);
    expect(policy.shouldPause(ignoredCount: 3), isTrue);
  });

  test('quiet hours allow daytime outside midnight range', () {
    expect(
      policy.isQuietHour(
        localTime: DateTime(2026, 12, 9, 15),
        quietStartHour: 22,
        quietEndHour: 7,
      ),
      isFalse,
    );
  });

  test('daily cap rejects a third reminder', () {
    expect(policy.canScheduleDaily(alreadyScheduledToday: 3), isFalse);
  });
}

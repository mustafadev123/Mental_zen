class ReminderPolicy {
  const ReminderPolicy();

  bool isQuietHour({
    required DateTime localTime,
    required int quietStartHour,
    required int quietEndHour,
  }) {
    final hour = localTime.hour;
    if (quietStartHour == quietEndHour) return true;
    if (quietStartHour < quietEndHour) {
      return hour >= quietStartHour && hour < quietEndHour;
    }
    return hour >= quietStartHour || hour < quietEndHour;
  }

  bool canScheduleDaily({required int alreadyScheduledToday}) =>
      alreadyScheduledToday < 2;

  bool shouldPause({required int ignoredCount}) => ignoredCount >= 3;
}

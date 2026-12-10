import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/providers/core_providers.dart';
import '../../../core/providers/telemetry_providers.dart';
import '../../../data/repositories/firestore_reminder_repository.dart';
import '../../../data/services/firebase_push_notifications.dart';
import '../../../domain/models/reminder_settings.dart';
import '../../../domain/repositories/reminder_repository.dart';
import '../../../domain/repositories/save_outcome.dart';
import '../../../domain/services/push_notifications.dart';
import '../../../domain/services/telemetry.dart';
import '../../auth/application/auth_providers.dart';

final pushNotificationsProvider = Provider<PushNotifications>(
  (ref) => FirebasePushNotifications(FirebaseMessaging.instance),
);

final reminderRepositoryProvider = Provider<ReminderRepository>((ref) {
  final uid = ref.watch(currentUidProvider);
  if (uid == null) throw StateError('No signed-in user.');
  return FirestoreReminderRepository(
    ref.watch(firestoreProvider),
    ref.watch(timezoneSourceProvider),
    uid: uid,
  );
});

final reminderSettingsProvider = StreamProvider<ReminderSettings?>(
  (ref) => ref.watch(reminderRepositoryProvider).watchSettings(),
);

final reminderLogProvider = StreamProvider<List<ReminderEvent>>(
  (ref) => ref.watch(reminderRepositoryProvider).watchLog(),
);

/// Re-read when the app returns to the foreground (the user may have
/// changed it in system settings).
final notificationPermissionProvider = FutureProvider<NotificationPermission>(
  (ref) => ref.watch(pushNotificationsProvider).permission(),
);

/// Asks for permission and registers this device. Returns the permission;
/// the settings are only touched when a token is available.
Future<NotificationPermission> registerThisDevice(
  WidgetRef ref,
  ReminderSettings settings,
) async {
  final push = ref.read(pushNotificationsProvider);
  final permission = await push.requestPermission();
  ref.invalidate(notificationPermissionProvider);
  if (permission != NotificationPermission.granted) return permission;
  final token = await push.token();
  if (token != null && !settings.tokens.contains(token)) {
    await ref.read(reminderRepositoryProvider).addToken(settings, token);
  }
  return permission;
}

/// Saves the settings and, when reminders are on, registers this device.
Future<({SaveOutcome outcome, NotificationPermission? permission})>
saveReminderSettings(WidgetRef ref, ReminderSettings settings) async {
  final outcome = await ref.read(reminderRepositoryProvider).save(settings);
  ref.read(analyticsProvider).log(AppEvent.remindersUpdated);
  if (!settings.enabled) return (outcome: outcome, permission: null);
  final permission = await registerThisDevice(ref, settings);
  return (outcome: outcome, permission: permission);
}

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../domain/models/reminder_settings.dart';
import '../../../domain/services/push_notifications.dart';
import '../application/reminder_providers.dart';

/// Keeps this device registered for reminders while they are on, follows
/// token refreshes, and shows reminders that arrive while the app is open.
/// Push problems never affect the rest of the app.
class ReminderDeviceSync extends ConsumerStatefulWidget {
  const ReminderDeviceSync({super.key, required this.child});

  final Widget child;

  @override
  ConsumerState<ReminderDeviceSync> createState() => _ReminderDeviceSyncState();
}

class _ReminderDeviceSyncState extends ConsumerState<ReminderDeviceSync>
    with WidgetsBindingObserver {
  final _subscriptions = <StreamSubscription<String>>[];
  bool _registering = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    try {
      final push = ref.read(pushNotificationsProvider);
      _subscriptions
        ..add(push.onTokenRefresh.listen(_register, onError: (_) {}))
        ..add(push.onForegroundMessage.listen(_show, onError: (_) {}));
    } catch (_) {
      // Push unavailable on this device.
    }
    // Register when reminders are (or become) on.
    ref.listenManual<AsyncValue<ReminderSettings?>>(reminderSettingsProvider, (
      previous,
      next,
    ) {
      final wasOn = previous?.value?.enabled ?? false;
      if (next.value?.enabled == true && !wasOn) _register();
    }, fireImmediately: true);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    for (final subscription in _subscriptions) {
      subscription.cancel();
    }
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      // The user may have changed notification permission in settings.
      ref.invalidate(notificationPermissionProvider);
    }
  }

  void _show(String body) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(body)));
  }

  Future<void> _register([String? refreshed]) async {
    final settings = ref.read(reminderSettingsProvider).value;
    if (_registering || settings == null || !settings.enabled) return;
    _registering = true;
    try {
      final push = ref.read(pushNotificationsProvider);
      if (await push.permission() != NotificationPermission.granted) return;
      final token = refreshed ?? await push.token();
      if (token != null && !settings.tokens.contains(token)) {
        await ref.read(reminderRepositoryProvider).addToken(settings, token);
      }
    } catch (_) {
      // Retried on the next settings change or app start.
    } finally {
      _registering = false;
    }
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

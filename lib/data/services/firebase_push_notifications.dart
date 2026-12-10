import 'package:app_settings/app_settings.dart';
import 'package:firebase_messaging/firebase_messaging.dart';

import '../../domain/services/push_notifications.dart';

class FirebasePushNotifications implements PushNotifications {
  FirebasePushNotifications(this._messaging);

  final FirebaseMessaging _messaging;

  static NotificationPermission _map(NotificationSettings settings) =>
      switch (settings.authorizationStatus) {
        AuthorizationStatus.authorized ||
        AuthorizationStatus.provisional => NotificationPermission.granted,
        AuthorizationStatus.denied ||
        AuthorizationStatus.deniedPermanently => NotificationPermission.denied,
        AuthorizationStatus.notDetermined =>
          NotificationPermission.notDetermined,
      };

  @override
  Future<NotificationPermission> permission() async =>
      _map(await _messaging.getNotificationSettings());

  @override
  Future<NotificationPermission> requestPermission() async =>
      _map(await _messaging.requestPermission());

  @override
  Future<String?> token() async {
    try {
      // Registration tokens are what the scheduler's Admin SDK
      // sendEachForMulticast() targets; register()/onRegistered give an
      // installation id for direct send instead.
      // ignore: deprecated_member_use
      return await _messaging.getToken();
    } catch (_) {
      // No Play services, emulator without push, or offline.
      return null;
    }
  }

  @override
  // ignore: deprecated_member_use
  Stream<String> get onTokenRefresh => _messaging.onTokenRefresh;

  @override
  Stream<String> get onForegroundMessage => FirebaseMessaging.onMessage
      .where((m) => m.data['type'] == 'reminder')
      .map((m) => m.notification?.body ?? 'Time for a quick check-in.');

  @override
  Future<void> openSettings() =>
      AppSettings.openAppSettings(type: AppSettingsType.notification);
}

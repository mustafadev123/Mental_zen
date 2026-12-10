/// Notification permission as the app needs it.
enum NotificationPermission { granted, denied, notDetermined }

/// Push notifications (FCM) behind an interface so tests use a fake.
abstract interface class PushNotifications {
  Future<NotificationPermission> permission();

  /// Asks the user if they have not answered yet.
  Future<NotificationPermission> requestPermission();

  /// This device's token, or null if push is unavailable.
  Future<String?> token();

  Stream<String> get onTokenRefresh;

  /// Body text of reminders that arrive while the app is open.
  Stream<String> get onForegroundMessage;

  /// Opens the system notification settings for this app.
  Future<void> openSettings();
}

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Toggles Android FLAG_SECURE so the recent-apps switcher shows a blank
/// thumbnail instead of journal content. A no-op on other platforms.
class SecureWindow {
  const SecureWindow();

  static const _channel = MethodChannel('mental_zen/secure_window');

  Future<void> setSecure(bool secure) async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return;
    try {
      await _channel.invokeMethod<void>('setSecure', secure);
    } on MissingPluginException {
      // Not available (tests, other embedders).
    } on PlatformException {
      // Best effort; the in-app privacy cover still applies.
    }
  }
}

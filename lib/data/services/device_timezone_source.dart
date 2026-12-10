import 'package:flutter_timezone/flutter_timezone.dart';

import '../../domain/services/timezone_source.dart';

class DeviceTimezoneSource implements TimezoneSource {
  const DeviceTimezoneSource();

  @override
  Future<String> currentIana() async {
    try {
      final info = await FlutterTimezone.getLocalTimezone();
      return info.identifier.isEmpty ? 'UTC' : info.identifier;
    } catch (_) {
      return 'UTC';
    }
  }
}

/// Supplies the device's IANA timezone name, e.g. "America/New_York".
abstract interface class TimezoneSource {
  Future<String> currentIana();
}

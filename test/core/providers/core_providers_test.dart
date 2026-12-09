import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mental_zen/core/providers/core_providers.dart';
import 'package:mental_zen/domain/services/clock.dart';

void main() {
  test('clock dependency can be overridden for deterministic tests', () {
    final fixedTime = DateTime.utc(2026, 12, 9);
    final container = ProviderContainer(
      overrides: [clockProvider.overrideWithValue(FixedClock(fixedTime))],
    );
    addTearDown(container.dispose);

    expect(container.read(clockProvider).now(), fixedTime);
  });
}

class FixedClock implements Clock {
  const FixedClock(this.value);

  final DateTime value;

  @override
  DateTime now() => value;
}

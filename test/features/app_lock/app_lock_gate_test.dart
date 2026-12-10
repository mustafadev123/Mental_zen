import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mental_zen/core/providers/core_providers.dart';
import 'package:mental_zen/core/security/pin_hasher.dart';
import 'package:mental_zen/core/theme/app_theme.dart';
import 'package:mental_zen/domain/models/app_lock_settings.dart';
import 'package:mental_zen/domain/repositories/app_lock_store.dart';
import 'package:mental_zen/domain/services/biometric_authenticator.dart';
import 'package:mental_zen/domain/services/clock.dart';
import 'package:mental_zen/features/app_lock/application/app_lock_controller.dart';
import 'package:mental_zen/features/app_lock/presentation/app_lock_gate.dart';

const _pin = '2468';
const _hasher = PinHasher(iterations: 1000);

class _FakeUser implements User {
  @override
  String get uid => 'user-1';

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _MemoryStore implements AppLockStore {
  final data = <String, AppLockSettings>{};

  @override
  Future<void> clear(String uid) async => data.remove(uid);

  @override
  Future<AppLockSettings> read(String uid) async =>
      data[uid] ?? const AppLockSettings();

  @override
  Future<void> write(String uid, AppLockSettings settings) async =>
      data[uid] = settings;
}

class _FakeBiometrics implements BiometricAuthenticator {
  _FakeBiometrics({this.available = false, this.succeeds = true});

  final bool available;
  final bool succeeds;
  int prompts = 0;

  @override
  Future<bool> authenticate(String reason) async {
    prompts++;
    return succeeds;
  }

  @override
  Future<bool> isAvailable() async => available;
}

class _MutableClock implements Clock {
  DateTime value = DateTime.utc(2026, 12, 9, 21);

  @override
  DateTime now() => value;
}

late PinHash _pinHash;

AppLockSettings _enabled({bool biometrics = false}) => AppLockSettings(
  enabled: true,
  biometricsEnabled: biometrics,
  pinHash: _pinHash.hash,
  pinSalt: _pinHash.salt,
  pinIterations: _pinHash.iterations,
);

Widget _app({
  required Stream<User?> auth,
  required _MemoryStore store,
  required _MutableClock clock,
  _FakeBiometrics? biometrics,
}) {
  return ProviderScope(
    overrides: [
      firebaseReadyProvider.overrideWithValue(true),
      authStateProvider.overrideWith((ref) => auth),
      appLockStoreProvider.overrideWithValue(store),
      biometricAuthenticatorProvider.overrideWithValue(
        biometrics ?? _FakeBiometrics(),
      ),
      pinHasherProvider.overrideWithValue(_hasher),
      clockProvider.overrideWithValue(clock),
    ],
    child: MaterialApp(
      theme: AppTheme.dark,
      builder: (context, child) => AppLockGate(child: child!),
      home: const Scaffold(body: Text('Private journal')),
    ),
  );
}

final _content = find.text('Private journal');
final _lockTitle = find.text('Unlock Mental Zen');

Future<void> _enterPin(WidgetTester tester, String pin) async {
  for (final digit in pin.split('')) {
    await tester.tap(find.bySemanticsLabel(digit));
    await tester.pump();
  }
  await tester.tap(find.bySemanticsLabel('Unlock'));
  await tester.pumpAndSettle();
}

Future<void> _sendToBackground(WidgetTester tester) async {
  for (final state in [
    AppLifecycleState.inactive,
    AppLifecycleState.hidden,
    AppLifecycleState.paused,
  ]) {
    tester.binding.handleAppLifecycleStateChanged(state);
  }
  await tester.pump();
}

Future<void> _bringToForeground(WidgetTester tester) async {
  for (final state in [
    AppLifecycleState.hidden,
    AppLifecycleState.inactive,
    AppLifecycleState.resumed,
  ]) {
    tester.binding.handleAppLifecycleStateChanged(state);
  }
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(() async {
    _pinHash = await _hasher.hash(_pin);
  });

  setUp(() {
    // The secure-window channel has no native side in tests.
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('mental_zen/secure_window'),
          (_) async => null,
        );
  });

  testWidgets('cold start with a remembered session shows the lock', (
    tester,
  ) async {
    final store = _MemoryStore()..data['user-1'] = _enabled();
    await tester.pumpWidget(
      _app(
        auth: Stream.value(_FakeUser()),
        store: store,
        clock: _MutableClock(),
      ),
    );
    await tester.pumpAndSettle();

    expect(_lockTitle, findsOneWidget);
    expect(_content.hitTestable(), findsNothing);

    await _enterPin(tester, _pin);

    expect(_lockTitle, findsNothing);
    expect(_content.hitTestable(), findsOneWidget);
  });

  testWidgets('a wrong PIN keeps the app locked', (tester) async {
    final store = _MemoryStore()..data['user-1'] = _enabled();
    await tester.pumpWidget(
      _app(
        auth: Stream.value(_FakeUser()),
        store: store,
        clock: _MutableClock(),
      ),
    );
    await tester.pumpAndSettle();

    await _enterPin(tester, '1111');

    expect(find.text('Incorrect PIN. Try again.'), findsOneWidget);
    expect(_content.hitTestable(), findsNothing);
    expect(store.data['user-1']!.failedAttempts, 1);
  });

  testWidgets('five wrong PINs start a cooldown', (tester) async {
    final clock = _MutableClock();
    final store = _MemoryStore()..data['user-1'] = _enabled();
    await tester.pumpWidget(
      _app(auth: Stream.value(_FakeUser()), store: store, clock: clock),
    );
    await tester.pumpAndSettle();

    for (var i = 0; i < 5; i++) {
      await _enterPin(tester, '1111');
    }

    expect(find.textContaining('Too many attempts'), findsOneWidget);
    expect(
      store.data['user-1']!.lockoutUntil,
      clock.value.add(const Duration(seconds: 30)),
    );
    // Stop the countdown ticker before the test ends.
    clock.value = clock.value.add(const Duration(minutes: 1));
    await tester.pump(const Duration(seconds: 1));
  });

  testWidgets('locks after 5 minutes in the background, not before', (
    tester,
  ) async {
    final clock = _MutableClock();
    final auth = StreamController<User?>();
    final store = _MemoryStore()..data['user-1'] = _enabled();
    await tester.pumpWidget(
      _app(auth: auth.stream, store: store, clock: clock),
    );
    // Fresh sign-in: signed out first, then the user appears.
    auth.add(null);
    await tester.pumpAndSettle();
    auth.add(_FakeUser());
    await tester.pumpAndSettle();
    expect(_content.hitTestable(), findsOneWidget, reason: 'fresh sign-in');

    await _sendToBackground(tester);
    clock.value = clock.value.add(const Duration(minutes: 4));
    await _bringToForeground(tester);
    expect(_lockTitle, findsNothing);

    await _sendToBackground(tester);
    clock.value = clock.value.add(const Duration(minutes: 5));
    await _bringToForeground(tester);
    expect(_lockTitle, findsOneWidget);
    expect(_content.hitTestable(), findsNothing);
    await auth.close();
  });

  testWidgets('content is covered while the app is inactive', (tester) async {
    final auth = StreamController<User?>();
    final store = _MemoryStore()..data['user-1'] = _enabled();
    await tester.pumpWidget(
      _app(auth: auth.stream, store: store, clock: _MutableClock()),
    );
    auth
      ..add(null)
      ..add(_FakeUser());
    await tester.pumpAndSettle();

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    await tester.pump();
    expect(_content.hitTestable(), findsNothing);

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    expect(_content.hitTestable(), findsOneWidget);
    await auth.close();
  });

  testWidgets('fingerprint is offered first and unlocks', (tester) async {
    final biometrics = _FakeBiometrics(available: true);
    final store = _MemoryStore()..data['user-1'] = _enabled(biometrics: true);
    await tester.pumpWidget(
      _app(
        auth: Stream.value(_FakeUser()),
        store: store,
        clock: _MutableClock(),
        biometrics: biometrics,
      ),
    );
    await tester.pumpAndSettle();

    expect(biometrics.prompts, 1);
    expect(_lockTitle, findsNothing);
    expect(_content.hitTestable(), findsOneWidget);
  });

  testWidgets('failed fingerprint falls back to the PIN pad', (tester) async {
    final biometrics = _FakeBiometrics(available: true, succeeds: false);
    final store = _MemoryStore()..data['user-1'] = _enabled(biometrics: true);
    await tester.pumpWidget(
      _app(
        auth: Stream.value(_FakeUser()),
        store: store,
        clock: _MutableClock(),
        biometrics: biometrics,
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Fingerprint not recognised. Use your PIN.'), findsOne);
    await _enterPin(tester, _pin);
    expect(_content.hitTestable(), findsOneWidget);
  });

  testWidgets('with the lock off the app never locks', (tester) async {
    final clock = _MutableClock();
    await tester.pumpWidget(
      _app(
        auth: Stream.value(_FakeUser()),
        store: _MemoryStore(),
        clock: clock,
      ),
    );
    await tester.pumpAndSettle();
    expect(_content.hitTestable(), findsOneWidget);

    await _sendToBackground(tester);
    clock.value = clock.value.add(const Duration(hours: 2));
    await _bringToForeground(tester);
    expect(_lockTitle, findsNothing);
  });

  test('enable stores only a hash and disable needs the PIN', () async {
    final store = _MemoryStore();
    final container = ProviderContainer(
      overrides: [
        authStateProvider.overrideWith((ref) => Stream.value(_FakeUser())),
        appLockStoreProvider.overrideWithValue(store),
        biometricAuthenticatorProvider.overrideWithValue(_FakeBiometrics()),
        pinHasherProvider.overrideWithValue(_hasher),
        clockProvider.overrideWithValue(_MutableClock()),
      ],
    );
    addTearDown(container.dispose);
    container.listen(appLockControllerProvider, (_, _) {});
    await container.read(authStateProvider.future);
    await Future<void>.delayed(Duration.zero);
    final controller = container.read(appLockControllerProvider.notifier);

    await controller.enable(_pin);
    final saved = store.data['user-1']!;
    expect(saved.enabled, isTrue);
    expect(saved.toJson().values, isNot(contains(_pin)));

    expect(await controller.disable('0000'), PinResult.wrong);
    expect(container.read(appLockControllerProvider).enabled, isTrue);
    expect(await controller.disable(_pin), PinResult.success);
    expect(container.read(appLockControllerProvider).enabled, isFalse);
    expect(store.data.containsKey('user-1'), isFalse);
  });
}

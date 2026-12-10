import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mental_zen/core/theme/app_theme.dart';
import 'package:mental_zen/domain/models/reminder_settings.dart';
import 'package:mental_zen/domain/services/push_notifications.dart';
import 'package:mental_zen/features/auth/application/auth_providers.dart';
import 'package:mental_zen/features/reminders/application/reminder_providers.dart';
import 'package:mental_zen/features/reminders/presentation/reminder_device_sync.dart';
import 'package:mental_zen/features/reminders/presentation/reminders_screen.dart';

import '../../support/fakes.dart';

Widget _app(
  InMemoryReminderRepository repository,
  FakePushNotifications push, {
  double textScale = 1,
  Widget home = const RemindersScreen(),
}) {
  return ProviderScope(
    overrides: [
      reminderRepositoryProvider.overrideWithValue(repository),
      pushNotificationsProvider.overrideWithValue(push),
      timezoneSourceProvider.overrideWithValue(const FixedTimezone()),
    ],
    child: MaterialApp(
      theme: AppTheme.dark,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context)
            .copyWith(textScaler: TextScaler.linear(textScale)),
        child: child!,
      ),
      home: home,
    ),
  );
}

void _setSize(WidgetTester tester, Size size) {
  tester.view
    ..physicalSize = size
    ..devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

ReminderSettings _settings({
  bool enabled = true,
  List<ClockTime> times = const [ClockTime(20, 0)],
  List<String> tokens = const [],
  DateTime? resumedAt,
}) => ReminderSettings.fromMap(
  {
    ...ReminderSettings.defaults(
      timezone: 'America/New_York',
      enabled: enabled,
    ).copyWith(times: times).toMap(),
    'tokens': tokens,
  },
  fallbackTimezone: 'America/New_York',
  resumedAt: resumedAt,
);

ReminderEvent _event(
  String id, {
  ReminderAction action = ReminderAction.suppressed,
  SuppressionReason? reason,
  DateTime? createdAt,
}) => ReminderEvent(
  id: id,
  localDate: '2026-12-09',
  time: const ClockTime(20, 0),
  goal: ReminderGoal.checkIn,
  action: action,
  reason: reason,
  sentToday: action == ReminderAction.sent ? 1 : 0,
  dailyCap: 1,
  quietStart: const ClockTime(22, 0),
  quietEnd: const ClockTime(7, 0),
  ignoredInARow: reason == SuppressionReason.paused ? 3 : 0,
  createdAt: createdAt,
);

void main() {
  late InMemoryReminderRepository repository;
  late FakePushNotifications push;

  setUp(() {
    repository = InMemoryReminderRepository();
    push = FakePushNotifications();
  });

  testWidgets('off by default with an empty log', (tester) async {
    _setSize(tester, const Size(400, 1800));
    await tester.pumpWidget(_app(repository, push));
    await tester.pumpAndSettle();

    final toggle = tester.widget<SwitchListTile>(find.byType(SwitchListTile));
    expect(toggle.value, isFalse);
    expect(find.text('8:00 PM'), findsOneWidget);
    expect(find.textContaining('Nothing yet.'), findsOneWidget);
    expect(push.requests, 0);
  });

  testWidgets('turning on asks permission, saves and registers the device', (
    tester,
  ) async {
    _setSize(tester, const Size(400, 1800));
    await tester.pumpWidget(_app(repository, push));
    await tester.pumpAndSettle();

    await _tap(tester, find.byType(SwitchListTile));
    expect(find.text('Reminders on.'), findsOneWidget);
    expect(push.requests, 1);
    expect(repository.settings?.enabled, isTrue);
    expect(repository.settings?.timezone, 'America/New_York');
    expect(repository.settings?.tokens, ['device-token']);
  });

  testWidgets('blocked notifications show a banner with Open settings', (
    tester,
  ) async {
    _setSize(tester, const Size(400, 1800));
    push.answer = NotificationPermission.denied;
    await tester.pumpWidget(_app(repository, push));
    await tester.pumpAndSettle();

    await _tap(tester, find.byType(SwitchListTile));
    expect(repository.settings?.enabled, isTrue);
    expect(repository.settings?.tokens, isEmpty);
    expect(find.textContaining('Notifications are blocked'), findsOneWidget);

    await _tap(tester, find.text('Open settings'));
    expect(push.settingsOpened, 1);
  });

  testWidgets('edits are saved together with Save changes', (tester) async {
    _setSize(tester, const Size(400, 1800));
    repository.settings = _settings(tokens: ['device-token']);
    await tester.pumpWidget(_app(repository, push));
    await tester.pumpAndSettle();

    final save = find.widgetWithText(FilledButton, 'Save changes');
    expect(tester.widget<FilledButton>(save).onPressed, isNull);

    await _tap(tester, find.widgetWithText(ChoiceChip, 'Journal entry'));
    await _tap(tester, find.text('Weekdays'));
    await _tap(tester, find.text('2 a day'));
    await _tap(tester, find.text('Add time'));
    await _tap(tester, find.text('OK'));
    expect(find.text('9:00 AM'), findsOneWidget);

    await _tap(tester, save);
    expect(find.text('Reminders updated.'), findsOneWidget);
    final saved = repository.saves.last;
    expect(saved.goal, ReminderGoal.journal);
    expect(saved.days, {1, 2, 3, 4, 5});
    expect(saved.dailyCap, 2);
    expect(saved.toMap()['times'], ['09:00', '20:00']);
    expect(saved.tokens, ['device-token']);
  });

  testWidgets('a time inside quiet hours is not saved', (tester) async {
    _setSize(tester, const Size(400, 1800));
    repository.settings = _settings(
      enabled: false,
      times: const [ClockTime(23, 0)],
    );
    await tester.pumpWidget(_app(repository, push));
    await tester.pumpAndSettle();

    await _tap(tester, find.byType(SwitchListTile));
    expect(
      find.text('11:00 PM falls inside your quiet hours.'),
      findsOneWidget,
    );
    expect(repository.saves, isEmpty);
  });

  testWidgets('a failed save says so', (tester) async {
    _setSize(tester, const Size(400, 1800));
    repository.failNext = true;
    await tester.pumpWidget(_app(repository, push));
    await tester.pumpAndSettle();

    await _tap(tester, find.byType(SwitchListTile));
    expect(find.text('Couldn\'t save reminders. Try again.'), findsOneWidget);
  });

  testWidgets('the log explains each send and suppression', (tester) async {
    _setSize(tester, const Size(400, 1800));
    repository.settings = _settings();
    repository.log.addAll([
      _event('b', reason: SuppressionReason.goalMet),
      _event('a', action: ReminderAction.sent),
    ]);
    await tester.pumpWidget(_app(repository, push));
    await tester.pumpAndSettle();

    expect(find.text('Not sent · Wed, Dec 9 · 8:00 PM'), findsOneWidget);
    expect(find.text('Sent · Wed, Dec 9 · 8:00 PM'), findsOneWidget);
    expect(
      find.text('Not sent: you had already done a mood check-in that day.'),
      findsOneWidget,
    );
    expect(find.textContaining('It was reminder 1 of 1'), findsOneWidget);
  });

  testWidgets('paused reminders can be resumed', (tester) async {
    _setSize(tester, const Size(400, 1800));
    repository.settings = _settings();
    repository.log.add(
      _event(
        'p',
        reason: SuppressionReason.paused,
        createdAt: DateTime(2026, 12, 9, 20),
      ),
    );
    await tester.pumpWidget(_app(repository, push));
    await tester.pumpAndSettle();

    expect(find.textContaining('Reminders are paused'), findsOneWidget);
    await _tap(tester, find.text('Resume'));
    expect(repository.resumedAt, isNotNull);
    expect(find.textContaining('Reminders are paused'), findsNothing);
    expect(find.text('Reminders resumed.'), findsOneWidget);
  });

  testWidgets('fits a small phone at 2x text', (tester) async {
    _setSize(tester, const Size(320, 640));
    repository.settings = _settings();
    repository.log.add(_event('a', action: ReminderAction.sent));
    await tester.pumpWidget(_app(repository, push, textScale: 2));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  group('device sync', () {
    Widget sync() =>
        const Scaffold(body: ReminderDeviceSync(child: Text('App')));

    testWidgets('registers this device when reminders are on', (tester) async {
      repository.settings = _settings();
      push.current = NotificationPermission.granted;
      await tester.pumpWidget(_app(repository, push, home: sync()));
      await tester.pumpAndSettle();
      expect(repository.settings?.tokens, ['device-token']);

      push.refreshes.add('new-token');
      await tester.pumpAndSettle();
      expect(repository.settings?.tokens, ['device-token', 'new-token']);
    });

    testWidgets('does nothing while reminders are off or blocked', (
      tester,
    ) async {
      repository.settings = _settings(enabled: false);
      push.current = NotificationPermission.granted;
      await tester.pumpWidget(_app(repository, push, home: sync()));
      await tester.pumpAndSettle();
      expect(repository.settings?.tokens, isEmpty);

      final blocked = InMemoryReminderRepository(settings: _settings());
      final denied = FakePushNotifications(
        current: NotificationPermission.denied,
      );
      await tester.pumpWidget(_app(blocked, denied, home: sync()));
      await tester.pumpAndSettle();
      expect(blocked.settings?.tokens, isEmpty);
    });

    testWidgets('a reminder arriving while open shows a message', (
      tester,
    ) async {
      await tester.pumpWidget(_app(repository, push, home: sync()));
      await tester.pumpAndSettle();
      push.messages.add('A 10-second mood check-in, whenever you\'re ready.');
      await tester.pumpAndSettle();
      expect(find.textContaining('10-second mood check-in'), findsOneWidget);
    });
  });
}

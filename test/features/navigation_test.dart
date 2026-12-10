import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mental_zen/core/providers/core_providers.dart';
import 'package:mental_zen/core/routing/app_routes.dart';
import 'package:mental_zen/core/theme/app_theme.dart';
import 'package:mental_zen/features/app_shell/app_shell.dart';
import 'package:mental_zen/core/providers/repository_providers.dart';
import 'package:mental_zen/features/auth/application/auth_providers.dart';
import 'package:mental_zen/features/reminders/application/reminder_providers.dart';

import '../support/fakes.dart';

Widget _app() {
  return ProviderScope(
    overrides: [
      authStateProvider.overrideWith((ref) => Stream<User?>.value(null)),
      moodRepositoryProvider.overrideWithValue(InMemoryMoodRepository()),
      journalRepositoryProvider.overrideWithValue(InMemoryJournalRepository()),
      resourceRepositoryProvider.overrideWithValue(
        InMemoryResourceRepository(),
      ),
      reminderRepositoryProvider.overrideWithValue(
        InMemoryReminderRepository(),
      ),
      pushNotificationsProvider.overrideWithValue(FakePushNotifications()),
      timezoneSourceProvider.overrideWithValue(const FixedTimezone()),
    ],
    child: MaterialApp(
      theme: AppTheme.dark,
      onGenerateRoute: AppRoutes.onGenerateRoute,
      home: const MainNavigationShell(),
    ),
  );
}

void main() {
  testWidgets('bottom navigation reaches all four tabs', (tester) async {
    _setSize(tester, const Size(390, 844));
    await tester.pumpWidget(_app());
    await tester.pumpAndSettle();

    expect(find.byType(NavigationBar), findsOneWidget);

    await tester.tap(find.text('Journal'));
    await tester.pumpAndSettle();
    expect(find.text('Write your first entry.'), findsOneWidget);

    await tester.tap(find.text('Insights').last);
    await tester.pumpAndSettle();
    expect(find.textContaining('Not enough data yet'), findsOneWidget);

    await tester.tap(find.text('Resources').last);
    await tester.pumpAndSettle();
    expect(find.text('Browse'), findsOneWidget);
  });

  testWidgets('profile opens settings, reminders and privacy', (tester) async {
    _setSize(tester, const Size(390, 844));
    await tester.pumpWidget(_app());
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Profile and settings'));
    await tester.pumpAndSettle();
    expect(find.text('Profile and settings'), findsOneWidget);

    await tester.tap(find.text('Reminders'));
    await tester.pumpAndSettle();
    expect(find.text('Why did I get this?'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();

    await tester.tap(find.text('Privacy and data'));
    await tester.pumpAndSettle();
    expect(find.text('Your data stays yours'), findsOneWidget);
  });

  testWidgets('crisis support is one tap from Today', (tester) async {
    _setSize(tester, const Size(390, 844));
    await tester.pumpWidget(_app());
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.text('Open').first);
    await tester.tap(find.text('Open').first);
    await tester.pumpAndSettle();
    expect(find.text('988 Suicide & Crisis Lifeline'), findsOneWidget);
  });

  testWidgets('landscape uses a navigation rail', (tester) async {
    _setSize(tester, const Size(844, 390));
    await tester.pumpWidget(_app());
    await tester.pumpAndSettle();

    expect(find.byType(NavigationRail), findsOneWidget);
    expect(find.byType(NavigationBar), findsNothing);
    expect(tester.takeException(), isNull);
  });
}

void _setSize(WidgetTester tester, Size size) {
  tester.view
    ..physicalSize = size
    ..devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

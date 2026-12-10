import 'dart:convert';
import 'dart:typed_data';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mental_zen/core/providers/core_providers.dart';
import 'package:mental_zen/core/providers/repository_providers.dart';
import 'package:mental_zen/core/providers/telemetry_providers.dart';
import 'package:mental_zen/core/theme/app_theme.dart';
import 'package:mental_zen/domain/models/app_lock_settings.dart';
import 'package:mental_zen/domain/models/journal_entry.dart';
import 'package:mental_zen/domain/models/mood_check_in.dart';
import 'package:mental_zen/domain/models/user_profile.dart';
import 'package:mental_zen/domain/repositories/account_repository.dart';
import 'package:mental_zen/domain/repositories/app_lock_store.dart';
import 'package:mental_zen/domain/repositories/auth_repository.dart';
import 'package:mental_zen/domain/services/telemetry.dart';
import 'package:mental_zen/features/app_lock/application/app_lock_controller.dart';
import 'package:mental_zen/features/auth/application/auth_providers.dart';
import 'package:mental_zen/features/privacy/application/key_providers.dart';
import 'package:mental_zen/features/privacy/application/privacy_providers.dart';
import 'package:mental_zen/features/privacy/presentation/privacy_screen.dart';

import '../../support/fakes.dart';

class _FakeAccount implements AccountRepository {
  int deletes = 0;
  Object? failDelete;

  @override
  Future<Map<String, Object?>> exportRecords() async => {
    'profile': {'timezone': 'UTC'},
  };

  @override
  Future<void> deleteAll() async {
    deletes++;
    final error = failDelete;
    failDelete = null;
    if (error != null) throw error;
  }
}

class _FakeSharer implements ExportSharer {
  String? fileName;
  Map<String, Object?>? json;
  bool fail = false;

  @override
  Future<void> share(Uint8List bytes, String name) async {
    if (fail) throw Exception('no share sheet');
    fileName = name;
    json = jsonDecode(utf8.decode(bytes)) as Map<String, Object?>;
  }
}

class _FakeAuth implements AuthRepository {
  int signOuts = 0;

  @override
  Future<void> signOut() async => signOuts++;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _LockStore implements AppLockStore {
  final cleared = <String>[];

  @override
  Future<AppLockSettings> read(String uid) async => const AppLockSettings();

  @override
  Future<void> write(String uid, AppLockSettings settings) async {}

  @override
  Future<void> clear(String uid) async => cleared.add(uid);
}

class _World {
  final account = _FakeAccount();
  final sharer = _FakeSharer();
  final auth = _FakeAuth();
  final lock = _LockStore();
  final vault = FakeKeyVault();
  final moods = InMemoryMoodRepository();
  final journal = InMemoryJournalRepository();
  final analytics = FakeAnalytics();
}

/// With [pushed], Privacy is opened on top of a home screen, as in the app.
Future<void> _pump(
  WidgetTester tester,
  _World world, {
  bool pushed = false,
}) async {
  final navigator = GlobalKey<NavigatorState>();
  tester.view
    ..physicalSize = const Size(420, 2400)
    ..devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        authStateProvider.overrideWith((ref) => Stream<User?>.value(null)),
        currentUidProvider.overrideWithValue('alice'),
        clockProvider.overrideWithValue(FixedClock(DateTime(2026, 12, 10, 9))),
        profileRepositoryProvider.overrideWithValue(
          InMemoryProfileRepository(
            const UserProfile(
              uid: 'alice',
              timezone: 'UTC',
              aiConsent: AiConsent(),
            ),
          ),
        ),
        accountRepositoryProvider.overrideWithValue(world.account),
        exportSharerProvider.overrideWithValue(world.sharer),
        authRepositoryProvider.overrideWithValue(world.auth),
        appLockStoreProvider.overrideWithValue(world.lock),
        keyVaultProvider.overrideWithValue(world.vault),
        moodRepositoryProvider.overrideWithValue(world.moods),
        journalRepositoryProvider.overrideWithValue(world.journal),
        analyticsProvider.overrideWithValue(world.analytics),
      ],
      child: MaterialApp(
        navigatorKey: navigator,
        theme: AppTheme.dark,
        home: pushed ? const Text('Home') : const PrivacyScreen(),
      ),
    ),
  );
  if (pushed) {
    navigator.currentState!.push(
      MaterialPageRoute<void>(builder: (_) => const PrivacyScreen()),
    );
  }
  await tester.pumpAndSettle();
}

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('export builds the JSON on the device and shares it', (
    tester,
  ) async {
    final world = _World();
    world.moods.days['2026-12-09'] = MoodCheckIn(
      score: 4,
      localDate: '2026-12-09',
      utcTimestamp: DateTime.utc(2026, 12, 9),
      timezone: 'UTC',
      note: 'Calm day',
    );
    world.journal.entries['e1'] = const JournalEntry(
      id: 'e1',
      body: 'Dear diary',
      tags: [],
      localDate: '2026-12-09',
      version: 1,
    );
    await _pump(tester, world);

    await _tap(tester, find.text('Export as JSON'));

    expect(world.sharer.fileName, 'mental-zen-export-2026-12-10.json');
    expect(world.sharer.json!['format'], 'mental-zen-export');
    expect(
      ((world.sharer.json!['journalEntries']! as List).single as Map)['body'],
      'Dear diary',
    );
    expect(
      ((world.sharer.json!['checkIns']! as List).single as Map)['note'],
      'Calm day',
    );
    expect(
      find.text('Export ready: 1 entries and 1 check-ins.'),
      findsOneWidget,
    );
    // A feature event only: nothing about what was exported.
    expect(world.analytics.events, [AppEvent.dataExported]);
  });

  testWidgets('a failed export offers Retry', (tester) async {
    final world = _World()..sharer.fail = true;
    await _pump(tester, world);
    await _tap(tester, find.text('Export as JSON'));
    expect(find.text('Couldn\'t export your data.'), findsOneWidget);

    world.sharer.fail = false;
    await _tap(tester, find.text('Retry'));
    expect(world.sharer.fileName, isNotNull);
  });

  testWidgets('delete needs DELETE typed, then removes everything', (
    tester,
  ) async {
    final world = _World();
    await _pump(tester, world);

    await _tap(tester, find.text('Delete all data'));
    final button = find.widgetWithText(FilledButton, 'Delete everything');
    expect(tester.widget<FilledButton>(button).onPressed, isNull);
    await tester.enterText(find.byType(TextField), 'delete');
    await tester.pump();
    expect(tester.widget<FilledButton>(button).onPressed, isNull);
    await tester.enterText(find.byType(TextField), 'DELETE');
    await tester.pump();
    await _tap(tester, button);

    expect(world.account.deletes, 1);
    expect(world.vault.calls, contains('forget'));
    expect(world.lock.cleared, ['alice']);
    expect(world.auth.signOuts, 1);
    expect(world.analytics.events, [AppEvent.accountDeleted]);
  });

  testWidgets('after deleting, the pushed screens close', (tester) async {
    final world = _World();
    await _pump(tester, world, pushed: true);

    await _tap(tester, find.text('Delete all data'));
    await tester.enterText(find.byType(TextField), 'DELETE');
    await tester.pump();
    await _tap(tester, find.widgetWithText(FilledButton, 'Delete everything'));

    expect(world.account.deletes, 1);
    expect(find.byType(PrivacyScreen), findsNothing);
    expect(find.text('Home'), findsOneWidget);
  });

  testWidgets('cancel deletes nothing', (tester) async {
    final world = _World();
    await _pump(tester, world);
    await _tap(tester, find.text('Delete all data'));
    await _tap(tester, find.text('Cancel'));
    expect(world.account.deletes, 0);
  });

  testWidgets('a failed delete can be retried safely', (tester) async {
    final world = _World()..account.failDelete = Exception('offline');
    await _pump(tester, world);
    await _tap(tester, find.text('Delete all data'));
    await tester.enterText(find.byType(TextField), 'DELETE');
    await tester.pump();
    await _tap(tester, find.text('Delete everything'));

    expect(
      find.text('Couldn\'t delete everything. It\'s safe to try again.'),
      findsOneWidget,
    );
    expect(world.auth.signOuts, 0);

    await _tap(tester, find.text('Retry'));
    await tester.enterText(find.byType(TextField), 'DELETE');
    await tester.pump();
    await _tap(tester, find.text('Delete everything'));
    expect(world.account.deletes, 2);
    expect(world.auth.signOuts, 1);
  });

  testWidgets('an old sign-in is asked to sign in again first', (tester) async {
    final world = _World()..account.failDelete = const RecentLoginRequired();
    await _pump(tester, world);
    await _tap(tester, find.text('Delete all data'));
    await tester.enterText(find.byType(TextField), 'DELETE');
    await tester.pump();
    await _tap(tester, find.text('Delete everything'));

    expect(find.text('Sign in again first'), findsOneWidget);
    await _tap(tester, find.widgetWithText(FilledButton, 'Sign out'));
    expect(world.auth.signOuts, 1);
    expect(world.vault.calls, isNot(contains('forget')));
  });

  testWidgets('accounts without a backup are asked to set a passphrase', (
    tester,
  ) async {
    final world = _World()..vault.passphrase = null;
    await _pump(tester, world);
    expect(find.text('Set a recovery passphrase'), findsOneWidget);

    await _tap(tester, find.text('Set a recovery passphrase'));
    final fields = find.byType(TextFormField);
    await tester.enterText(fields.at(0), 'correct horse');
    await tester.enterText(fields.at(1), 'correct horse');
    await _tap(tester, find.text('Save passphrase'));

    expect(world.vault.passphrase, 'correct horse');
    expect(find.text('Recovery passphrase saved.'), findsOneWidget);
    expect(find.text('Change recovery passphrase'), findsOneWidget);
  });
}

import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mental_zen/core/providers/core_providers.dart';
import 'package:mental_zen/core/theme/app_theme.dart';
import 'package:mental_zen/data/repositories/firebase_auth_repository.dart';
import 'package:mental_zen/domain/models/user_profile.dart';
import 'package:mental_zen/domain/repositories/auth_repository.dart';
import 'package:mental_zen/domain/repositories/profile_repository.dart';
import 'package:mental_zen/domain/services/timezone_source.dart';
import 'package:mental_zen/features/auth/application/auth_providers.dart';
import 'package:mental_zen/features/auth/presentation/auth_gate.dart';
import 'package:mental_zen/features/privacy/application/key_providers.dart';
import 'package:mental_zen/features/reminders/application/reminder_providers.dart';

import '../../support/fakes.dart';

class _FakeUser implements User {
  @override
  String get uid => 'user-1';

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeAuthRepository implements AuthRepository {
  Object? nextError;
  final calls = <String>[];

  Future<void> _record(String call) async {
    calls.add(call);
    final error = nextError;
    if (error != null) throw error;
  }

  @override
  Future<void> createAccount(String email, String password) =>
      _record('create:$email');

  @override
  Future<void> sendPasswordReset(String email) => _record('reset:$email');

  @override
  Future<void> signInWithEmail(String email, String password) =>
      _record('signIn:$email');

  @override
  Future<void> signInWithGoogle() => _record('google');

  @override
  Future<void> signOut() => _record('signOut');
}

class _FakeProfileRepository implements ProfileRepository {
  final controller = StreamController<UserProfile?>.broadcast();
  final completed = <Map<String, Object?>>[];
  bool fail = false;

  @override
  Future<void> completeOnboarding({
    required String uid,
    required String timezone,
    required bool remindersOptIn,
  }) async {
    if (fail) throw Exception('offline');
    completed.add({
      'uid': uid,
      'timezone': timezone,
      'reminders': remindersOptIn,
    });
    controller.add(
      UserProfile(uid: uid, timezone: timezone, aiConsent: const AiConsent()),
    );
  }

  @override
  Future<void> updateConsent(String uid, AiConsent consent) async {}

  @override
  Stream<UserProfile?> watch(String uid) async* {
    yield null;
    yield* controller.stream;
  }
}

class _FixedTimezone implements TimezoneSource {
  @override
  Future<String> currentIana() async => 'America/New_York';
}

Widget _gate({
  required User? user,
  required AuthRepository auth,
  ProfileRepository? profiles,
  FakePushNotifications? push,
  FakeKeyVault? vault,
}) {
  return ProviderScope(
    overrides: [
      firebaseReadyProvider.overrideWithValue(true),
      authStateProvider.overrideWith((ref) => Stream.value(user)),
      authRepositoryProvider.overrideWithValue(auth),
      timezoneSourceProvider.overrideWithValue(_FixedTimezone()),
      pushNotificationsProvider.overrideWithValue(
        push ?? FakePushNotifications(),
      ),
      if (profiles != null)
        profileRepositoryProvider.overrideWithValue(profiles),
      keyVaultProvider.overrideWithValue(vault ?? FakeKeyVault()),
    ],
    child: MaterialApp(
      theme: AppTheme.dark,
      home: const AuthGate(child: Text('Private app')),
    ),
  );
}

void main() {
  testWidgets('signed-out users see Sign In, not private screens', (
    tester,
  ) async {
    await tester.pumpWidget(_gate(user: null, auth: _FakeAuthRepository()));
    await tester.pumpAndSettle();

    expect(find.text('Your private space to reflect.'), findsOneWidget);
    expect(find.text('Continue with Google'), findsOneWidget);
    expect(find.text('Not a diagnostic or medical tool.'), findsOneWidget);
    expect(find.text('Private app'), findsNothing);
  });

  testWidgets('sign-in form validates email and password', (tester) async {
    final auth = _FakeAuthRepository();
    await tester.pumpWidget(_gate(user: null, auth: auth));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Sign in'));
    await tester.pump();

    expect(find.text('Enter a valid email address.'), findsOneWidget);
    expect(
      find.text('Password must be at least 8 characters.'),
      findsOneWidget,
    );
    expect(auth.calls, isEmpty);
  });

  testWidgets('wrong password shows under the password and keeps the email', (
    tester,
  ) async {
    final auth = _FakeAuthRepository()
      ..nextError = FirebaseAuthRepository.mapAuthError('invalid-credential');
    await tester.pumpWidget(_gate(user: null, auth: auth));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextFormField).at(0), 'sam@uni.edu');
    await tester.enterText(find.byType(TextFormField).at(1), 'wrongpass1');
    await tester.tap(find.text('Sign in'));
    await tester.pumpAndSettle();

    expect(auth.calls, ['signIn:sam@uni.edu']);
    expect(
      find.text('Incorrect password. Try again or reset it.'),
      findsOneWidget,
    );
    expect(find.text('sam@uni.edu'), findsOneWidget);
    expect(find.text('wrongpass1'), findsNothing);
  });

  testWidgets('cancelling Google sign-in shows no error', (tester) async {
    final auth = _FakeAuthRepository()..nextError = const AuthCancelled();
    await tester.pumpWidget(_gate(user: null, auth: auth));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Continue with Google'));
    await tester.pumpAndSettle();

    expect(auth.calls, ['google']);
    expect(find.textContaining('could not'), findsNothing);
  });

  testWidgets('first run walks three onboarding cards then opens the app', (
    tester,
  ) async {
    final profiles = _FakeProfileRepository();
    final push = FakePushNotifications();
    final vault = FakeKeyVault(passphrase: null, hasLocalKey: false);
    await tester.pumpWidget(
      _gate(
        user: _FakeUser(),
        auth: _FakeAuthRepository(),
        profiles: profiles,
        push: push,
        vault: vault,
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Your journal stays private'), findsOneWidget);
    // The passphrase card cannot be skipped.
    await tester.tap(find.text('Next'));
    await tester.pumpAndSettle();
    expect(find.text('Use at least 8 characters.'), findsOneWidget);
    await _enterPassphrase(tester, 'correct horse', 'correct hose');
    await tester.tap(find.text('Next'));
    await tester.pumpAndSettle();
    expect(find.text('The passphrases don\'t match.'), findsOneWidget);
    await _enterPassphrase(tester, 'correct horse', 'correct horse');
    await tester.tap(find.text('Next'));
    await tester.pumpAndSettle();
    expect(find.text('Not a diagnosis or medical advice'), findsOneWidget);
    await tester.tap(find.text('Next'));
    await tester.pumpAndSettle();
    expect(find.text('Reminders, only if you want them'), findsOneWidget);

    await tester.tap(find.text('Remind me to check in'));
    await tester.pump();
    await tester.tap(find.text('Get started'));
    await tester.pumpAndSettle();

    expect(profiles.completed.single, {
      'uid': 'user-1',
      'timezone': 'America/New_York',
      'reminders': true,
    });
    expect(push.requests, 1);
    // The key was backed up with the passphrase before the profile existed.
    expect(vault.calls, ['create']);
    expect(vault.passphrase, 'correct horse');
    expect(find.text('Private app'), findsOneWidget);
  });

  testWidgets('onboarding failure offers Retry and stays on the card', (
    tester,
  ) async {
    final profiles = _FakeProfileRepository()..fail = true;
    await tester.pumpWidget(
      _gate(user: _FakeUser(), auth: _FakeAuthRepository(), profiles: profiles),
    );
    await tester.pumpAndSettle();
    await _enterPassphrase(tester, 'correct horse', 'correct horse');
    await tester.tap(find.text('Next'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Next'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Get started'));
    await tester.pumpAndSettle();

    expect(find.text('Retry'), findsOneWidget);
    expect(find.text('Private app'), findsNothing);
  });

  testWidgets('a new phone asks for the passphrase before the app opens', (
    tester,
  ) async {
    final profiles = _FakeProfileRepository();
    final vault = FakeKeyVault(hasLocalKey: false);
    await tester.pumpWidget(
      _gate(
        user: _FakeUser(),
        auth: _FakeAuthRepository(),
        profiles: profiles,
        vault: vault,
      ),
    );
    await tester.pumpAndSettle();
    profiles.controller.add(
      const UserProfile(uid: 'user-1', timezone: 'UTC', aiConsent: AiConsent()),
    );
    await tester.pumpAndSettle();

    expect(find.text('Restore your journal'), findsOneWidget);
    expect(find.text('Private app'), findsNothing);

    await tester.enterText(find.byType(TextField), 'wrong guess');
    await tester.tap(find.text('Restore'));
    await tester.pumpAndSettle();
    expect(
      find.text('That passphrase doesn\'t match. Try again.'),
      findsOneWidget,
    );

    await tester.enterText(find.byType(TextField), 'correct horse');
    await tester.tap(find.text('Restore'));
    await tester.pumpAndSettle();
    expect(find.text('Private app'), findsOneWidget);
  });

  testWidgets('a forgotten passphrase can start over after a warning', (
    tester,
  ) async {
    final profiles = _FakeProfileRepository();
    final vault = FakeKeyVault(hasLocalKey: false);
    await tester.pumpWidget(
      _gate(
        user: _FakeUser(),
        auth: _FakeAuthRepository(),
        profiles: profiles,
        vault: vault,
      ),
    );
    await tester.pumpAndSettle();
    profiles.controller.add(
      const UserProfile(uid: 'user-1', timezone: 'UTC', aiConsent: AiConsent()),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Forgot passphrase?'));
    await tester.pumpAndSettle();
    expect(find.textContaining('stay locked for good'), findsOneWidget);
    await tester.tap(find.text('Start over'));
    await tester.pumpAndSettle();
    await _enterPassphrase(tester, 'a brand new one', 'a brand new one');
    await tester.tap(find.widgetWithText(FilledButton, 'Start over'));
    await tester.pumpAndSettle();

    expect(vault.calls, ['startOver']);
    expect(find.text('Private app'), findsOneWidget);
  });

  test('auth errors map to the field that caused them', () {
    expect(
      FirebaseAuthRepository.mapAuthError('wrong-password').field,
      AuthField.password,
    );
    expect(
      FirebaseAuthRepository.mapAuthError('email-already-in-use').field,
      AuthField.email,
    );
    expect(
      FirebaseAuthRepository.mapAuthError('network-request-failed').field,
      AuthField.general,
    );
  });
}

Future<void> _enterPassphrase(
  WidgetTester tester,
  String passphrase,
  String again,
) async {
  final fields = find.byType(TextFormField);
  await tester.enterText(fields.at(0), passphrase);
  await tester.enterText(fields.at(1), again);
  await tester.pump();
}

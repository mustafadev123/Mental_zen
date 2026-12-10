# Mental Zen

Mental Zen is a private mental wellness journal built with Flutter and Firebase. It was made by team Desi_hackers (Muhammad Mustufa and Praneeth Shankar Ravuri) for CSC 6360, Mobile Application Development.

Mental Zen is not a medical device and does not diagnose. Crisis support (988 Suicide & Crisis Lifeline) is in Resources, and the app shows it whenever a note or entry contains crisis language.

## Features

| Area | What it does |
|---|---|
| Sign-in and onboarding | Email and password or Google sign-in. Onboarding sets up a recovery passphrase |
| App lock | Optional biometric or PIN lock when the app returns from the background |
| Today | One mood check-in per day (1–5 with tags and an optional note), plus the daily reflective prompt |
| Journal | Entries encrypted with AES-256-GCM on the phone. Autosaved drafts, offline editing, conflict recovery |
| Insights | Mood trend chart, mood by tag, insight detail, and opt-in Wellness Insights (see [AI_FEATURE.md](AI_FEATURE.md)) |
| Resources | Cited coping resources (988, NIMH, NIH and others), saved items, offline content, and a crisis support screen |
| Reminders | Opt-in reminders with quiet hours, sent by a scheduled Function through FCM, with a delivery log |
| Privacy and data | Recovery passphrase, JSON export, delete derived insights, and delete all data |

The AI features are explained, with their evaluations, in [AI_FEATURE.md](AI_FEATURE.md). The design is in [ARCHITECTURE.md](ARCHITECTURE.md).

## Requirements

- Flutter 3.47.4 (Dart 3.13)
- Node 22 and Java 21, for the Firebase emulators and Functions
- Firebase CLI (`npm install -g firebase-tools`)

## Run locally (emulators)

```powershell
flutter pub get
npm --prefix functions install
npm --prefix functions run build
firebase emulators:start --project demo-mental-zen --only auth,firestore,functions
flutter run
```

On Windows, `./start-development.ps1` starts the emulators and then runs the app in Chrome. Debug builds use the emulators: Auth on port 9099, Firestore on 18080 and Functions on 5001. For a physical phone over USB, run `adb reverse` for the three ports and pass `--dart-define=EMULATOR_HOST=127.0.0.1` (see [ARCHITECTURE.md](ARCHITECTURE.md#running-locally)).

To use the real Firebase project, add `--dart-define=MENTAL_ZEN_PRODUCTION=true`. Analytics, Crashlytics and Remote Config are active only in production. See [docs/FIREBASE_SETUP.md](docs/FIREBASE_SETUP.md).

## Tests and evaluations

```powershell
flutter analyze
flutter test
firebase emulators:exec --project demo-mental-zen --only firestore "npm --prefix firestore-tests test && npm --prefix functions test"
dart run tool/evaluate_prompts.dart
dart run tool/evaluate_wellness.dart
```

See [TESTING.md](TESTING.md) for what each suite covers.

## Documentation

- [USER_GUIDE.md](USER_GUIDE.md): how to use the app
- [ARCHITECTURE.md](ARCHITECTURE.md): layers, data model and trust boundaries
- [SECURITY.md](SECURITY.md): encryption, rules and privacy
- [AI_FEATURE.md](AI_FEATURE.md): the prompt engine and Wellness Insights, with their evaluations
- [TESTING.md](TESTING.md): the test suites and CI
- [FINAL_PROJECT_REPORT.md](FINAL_PROJECT_REPORT.md): what was built, what changed and what is left
- [docs/](docs/): Firebase setup, demo script and checklists

## Team

Desi_hackers: Muhammad Mustufa and Praneeth Shankar Ravuri.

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

## System diagram

How a request flows end to end, from the screens through on-device logic to Firebase and back. Journal text is encrypted before it leaves the phone; only redacted text reaches the language model, and only after a separate opt-in.

```mermaid
flowchart TB
  USER(["User"])

  subgraph PHONE["Flutter app on the phone"]
    UI["Screens<br/>Sign-in · Onboarding · Today · Journal<br/>Insights · Resources · Reminders · Privacy"]
    STATE["Riverpod providers<br/>state and actions"]
    LOGIC["On-device logic, pure Dart<br/>reflective prompt engine · Wellness Analyzer A<br/>crisis check and safety filter · redactor<br/>AES-256-GCM encryption and key vault"]
    DATA["Data adapters<br/>Firestore · Functions · FCM · secure storage"]
    UI --> STATE
    STATE --> LOGIC
    STATE --> DATA
  end

  subgraph FIREBASE["Firebase"]
    AUTH["Authentication<br/>email and Google"]
    FS[("Cloud Firestore<br/>users/{uid}: moods, entries, insights,<br/>settings, reminderLog<br/>owner-only rules")]
    FA["Function: analyzeWellnessEntries<br/>consent, PII and crisis re-check, output filter"]
    FD["Function: deleteMyAccount<br/>idempotent cascade delete"]
    FR["Function: sendReminders<br/>scheduled, quiet hours, daily cap"]
    FCM["Cloud Messaging"]
    RC["Remote Config<br/>AI kill switch"]
    OBS["Analytics and Crashlytics<br/>no user text"]
  end

  OAI["OpenAI gpt-4o-mini<br/>strict JSON schema"]

  USER --> UI
  DATA -->|"sign in"| AUTH
  DATA -->|"ciphertext, scores, tags"| FS
  DATA <-->|"redacted entries, opt-in / filtered cards, never stored"| FA
  FA -->|"read consent"| FS
  FA <-->|"redacted text / cards"| OAI
  DATA -->|"delete all data"| FD
  FD --> FS
  FD --> AUTH
  FR -->|"read settings, write log"| FS
  FR -->|"push, no content"| FCM
  FCM -->|"reminder"| DATA
  RC -.->|"kill switch"| STATE
  DATA -.->|"8 events, scrubbed crashes"| OBS
```

## Screenshots

Taken on a Samsung phone against the Firebase emulators. All data is synthetic (a seeded demo account, "Alex").

| | | | |
|:---:|:---:|:---:|:---:|
| <img src="docs/screenshots/03-onboarding-passphrase.png" width="200" alt="Onboarding: recovery passphrase"> | <img src="docs/screenshots/10-today-reflective-prompt.png" width="200" alt="Today: reflective prompt"> | <img src="docs/screenshots/12-checkin-sheet.png" width="200" alt="Mood check-in sheet"> | <img src="docs/screenshots/14-journal-list.png" width="200" alt="Journal list"> |
| Onboarding: recovery passphrase | Today: reflective prompt | Mood check-in with tags and an encrypted note | Journal |
| <img src="docs/screenshots/16-insights-week.png" width="200" alt="Insights: weekly mood chart"> | <img src="docs/screenshots/19-insights-patterns.png" width="200" alt="Insights: mood by tag and patterns"> | <img src="docs/screenshots/24-wellness-on-device-cards.png" width="200" alt="Wellness Insights: on-device cards"> | <img src="docs/screenshots/25-wellness-ai-model-cards.png" width="200" alt="Wellness Insights: AI model cards"> |
| Insights: weekly mood chart | Mood by tag and patterns | Wellness Insights (on device) | Wellness Insights (AI model, redacted) |
| <img src="docs/screenshots/30-crisis-support.png" width="200" alt="Crisis support"> | <img src="docs/screenshots/33-reminders-delivery-log.png" width="200" alt="Reminders and delivery log"> | <img src="docs/screenshots/34-privacy-ai-controls.png" width="200" alt="Privacy: AI controls"> | <img src="docs/screenshots/35-privacy-security-data.png" width="200" alt="Privacy: security and data"> |
| Crisis support | Reminders: "Why did I get this?" | Privacy: per-feature AI consent | Security, export and delete all |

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
- [docs/](docs/): Firebase setup, demo script, presentation plan and checklists

## Team

Desi_hackers: Muhammad Mustufa and Praneeth Shankar Ravuri.

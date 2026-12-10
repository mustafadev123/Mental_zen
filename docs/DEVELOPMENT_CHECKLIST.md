# Development checklist

Work was done in phases, and the team reviewed and committed each phase.

- [x] Project setup, theme from the wireframes, Riverpod providers and routing
- [x] Sign-in (email/password, Google), onboarding and profile
- [x] Firebase project connected; Cloud Storage removed (Spark plan)
- [x] App lock with fingerprint, face or PIN
- [x] Firestore storage with on-device AES-GCM encryption
- [x] Mood check-in bottom sheet
- [x] Journal list and editor with autosave, offline drafts and conflict recovery
- [x] Reflective prompt engine to spec, and the Today screen
- [x] Insights: trends, mood by tag, insight detail
- [x] Resources and crisis support with saved items and offline content
- [x] Reminders with an FCM scheduler, quiet hours and a delivery log
- [x] Wellness Insights (on-device analyzer and optional AI model) and its evaluation
- [x] Recovery passphrase, JSON export, delete all data
- [x] Remote Config, Analytics, Crashlytics
- [x] Prompt engine held-out evaluation
- [x] CI, documentation, scheduler trigger script

## Environment notes

- Flutter 3.47.4 / Dart 3.13, Node 22, Java 21.
- The Firestore emulator runs on port 18080, because 8080 was taken on the development machine.

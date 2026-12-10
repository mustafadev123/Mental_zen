# Testing

## Commands

```powershell
dart format --output=none --set-exit-if-changed lib test tool
flutter analyze
flutter test --coverage

# Firestore rules and Functions (needs Java 21 and Node 22)
npm --prefix firestore-tests ci
npm --prefix functions ci
npm --prefix functions run build
firebase emulators:exec --project demo-mental-zen --only firestore "npm --prefix firestore-tests test && npm --prefix functions test"

# Evaluations (offline and deterministic)
dart run tool/evaluate_prompts.dart
dart run tool/evaluate_wellness.dart
```

## Suites

| Suite | Where | What it covers |
|---|---|---|
| Domain unit tests | `test/domain`, `test/domain/wellness` | Mood validation and day keys, prompt engine rules and boundaries, safety filter, crisis detector, reminder policy and quiet hours, VADER parity, redactor, wellness analyzer, data export, telemetry config |
| Core and data | `test/core`, `test/data` | AES-GCM round trip, tampering and nonce uniqueness; key vault (create, restore, wrong passphrase, start over); repositories against fakes |
| Widget and flow tests | `test/features/*` | Sign-in and onboarding with passphrase, restore and start over, app lock, check-in sheet, journal autosave and conflicts, insights and the wellness kill switch, resources and crisis, reminders, export and delete-all dialogs |
| Tool tests | `test/tool` | The wellness evaluation helpers |
| Firestore rules | `firestore-tests/rules.test.js` | 36 tests: owner-only access, field validation, server-only collections, profile delete, key backup format |
| Functions | `functions/test` | 40 tests: reminder policy and scheduler (with a simulated sender), the scheduler against the emulator, insight safety filters, cascade delete against the emulator (full delete, retry after a partial failure, a malformed uid) |

The Flutter tests use fakes from `test/support/fakes.dart` (in-memory repositories, `FakeKeyVault`, `FakeAnalytics`) and need no emulator or network.

## Evaluations

- `tool/evaluate_prompts.dart` scores the prompt engine and a fixed-prompt baseline on 23 frozen held-out scenarios and writes `evaluation/prompts/report.md`.
- `tool/evaluate_wellness.dart` scores Wellness Insights on 150 synthetic entries and on seeded histories, and writes `evaluation/wellness/report.md`.
- Analyzer B's results need `node functions/eval/run-model-eval.js` with an OpenAI key in `functions/.secret.local`.

Results and their limits are discussed in [AI_FEATURE.md](AI_FEATURE.md).

## Manual checks

- `npm --prefix functions run reminders:run -- --at 2026-12-01T09:00:00Z` runs one scheduler pass against the emulator and prints what it would send.
- The demo walk-through is in [docs/DEMO_SCRIPT.md](docs/DEMO_SCRIPT.md).

## Device end-to-end test (2026-12-10)

The full flow was run on a Samsung SM-S731U1 against the emulators:
- `adb reverse` for ports 9099, 18080 and 5001;
- `--dart-define=EMULATOR_HOST=127.0.0.1`;
- an OpenAI key, for Analyzer B.

It covered:
- sign-up, onboarding and the passphrase;
- restore on a "new device", including a wrong passphrase;
- check-in, prompt and "Why?";
- the journal with autosave and tags;
- every Insights view, Wellness Insights on the phone and through the AI model;
- resources and crisis support;
- reminders and a scheduler pass with its delivery log;
- export, app lock with PIN, the crisis-phrase pause, and Delete all data (the `deleteMyAccount` Function).

Bugs found and fixed:

| Bug | Fix |
|---|---|
| A physical phone couldn't reach the emulators: FlutterFire rewrote 127.0.0.1 to 10.0.2.2, and Android blocked plain HTTP | Host mapping turned off when `EMULATOR_HOST` is set; plain HTTP allowed in the debug manifest only |
| The Android Functions SDK rejected the placeholder emulator API key | Well-formed fake key in the demo options |
| Bottom sheets and scrolling pages drew their last button under the 3-button navigation bar | Bottom safe-area padding in every sheet and in `ResponsivePage` |
| An empty progress bar ("0 of 7 check-ins") looked full, because the M3 track used the mint accent | The theme sets the track color |
| After Delete all data, the user was signed out but still saw the Privacy screen | The app returns to the root screen (regression test added) |
| A sign-in field error stayed after the field was fixed | `AutovalidateMode.onUserInteractionIfError` |
| "Check in to start your streak" was shown during a 13-day streak | "Check in to keep your streak going" when a streak exists |
| Email accounts showed a blank name line on the profile card | The email is shown as the title |

## CI

[.github/workflows/flutter-ci.yml](.github/workflows/flutter-ci.yml) runs on every push and pull request. It has two jobs:

1. **flutter:** format check, analyze, tests with coverage (the lcov report is uploaded), and both evaluation tools.
2. **functions-and-rules:** the TypeScript build, then the rules and Functions tests inside the Firestore emulator.

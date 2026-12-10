# Architecture

Mental Zen is a Flutter app backed by Firebase: Auth, Firestore, Cloud Messaging, Cloud Functions, Remote Config, Analytics and Crashlytics.

Journal text is encrypted on the phone before it is stored, so the server never sees it in plaintext. This document covers:

- the layers and the trust boundaries;
- the data model;
- where the build differs from the proposal, and why.

## Layers

```mermaid
flowchart LR
  subgraph App["Flutter app (on the phone)"]
    UI["features/*/presentation<br/>widgets, screens"]
    APP["features/*/application<br/>Riverpod providers, actions"]
    DOM["domain/<br/>models, services, repository interfaces<br/>(pure Dart, no Flutter imports)"]
    DATA["data/<br/>Firestore, Functions, FCM,<br/>secure storage adapters"]
    CORE["core/<br/>security (AES-GCM, key vault),<br/>config, routing, theme"]
  end
  UI --> APP --> DOM
  APP --> DATA --> DOM
  DATA --> CORE
  DATA -->|"ciphertext, tags, scores"| FS[(Firestore)]
  DATA -->|"callable"| FN["Cloud Functions<br/>(TypeScript, 2nd gen)"]
  FN -->|"Admin SDK"| FS
  FN -->|"redacted text only"| OAI["OpenAI API"]
  FN -->|"push, no content"| FCM["FCM"]
```

- **Domain** (`lib/domain`) is pure Dart. It holds the models, the rules and the repository interfaces:
  - the prompt engine and the Wellness Insights analyzers;
  - the reminder policy and the validators;
  - the crisis check and the safety filter.

  The evaluation tools in `tool/` run this code with `dart run`, without Flutter.
- **Data** (`lib/data`) implements the interfaces with Firebase.
- **Application** providers (Riverpod) wire everything together. Tests replace the repositories, the clock, the push service, the key vault and the AI model client with fakes (`test/support/fakes.dart`).
- **Functions** (`functions/src`) own the work that must run on a server:
  - `sendReminders`: the reminder scheduler;
  - `analyzeWellnessEntries`: the proxy to the language model;
  - `deleteMyAccount`: cascade deletion;
  - `ping`: a readiness check.

  Each is split into pure logic (`policy.ts`, `analyze.ts`, `delete.ts`) with unit tests, and a thin `index.ts`.

## Trust boundaries

```mermaid
flowchart TB
  subgraph Device["Trusted: the user's phone"]
    K["Journal key<br/>(platform secure storage)"]
    P["Plaintext entries and notes"]
    R["Redactor + crisis check"]
  end
  subgraph Google["Firebase (sees ciphertext only)"]
    F["Firestore users/{uid}/...<br/>owner-only rules + schema validation"]
    B["settings/keyBackup<br/>key wrapped with the passphrase"]
  end
  subgraph Server["Cloud Functions"]
    W["analyzeWellnessEntries<br/>consent, crisis and safety checks"]
  end
  O["OpenAI"]
  P -->|"AES-256-GCM"| F
  K -->|"PBKDF2 + AES-GCM wrap"| B
  P --> R -->|"redacted, opt-in, on tap"| W --> O
```

- **Firestore rules** (`firestore.rules`):
  - Every document lives under `users/{uid}`, and only that user can read or write it (`request.auth.uid == uid`).
  - Every write is checked against the schema: field names, types and sizes, the 12-byte IV, a check-in's date matching its document id, version + 1 on edits, and timestamps set by the server.
  - `reminderLog` can only be written by the server.
  - `resources` is read-only for clients.
- **Encryption.** Journal bodies and check-in notes are encrypted with AES-256-GCM using a per-account key kept in platform secure storage. The document path is bound in as associated data, so ciphertext copied into another document won't decrypt.
  - **Trade-off:** strong privacy, but the server can't search or analyze text. Search and Insights therefore use tags and scores only, and Wellness Insights runs its text analysis on the phone.
- **Key recovery** (proposal §13). At onboarding the user sets a recovery passphrase:
  - PBKDF2-HMAC-SHA256 with 150,000 iterations and a random 16-byte salt, run in a background isolate, derives a wrapping key.
  - The journal key is wrapped with AES-GCM, and only the wrapped key is stored, in `settings/keyBackup`. The rules accept only a 48-byte wrapped key with at least 100,000 iterations.
  - On a new phone, the auth gate asks for the passphrase before any private screen opens.
  - A forgotten passphrase can't be recovered. "Start over" creates a new key, and older entries stay locked; onboarding and the restore screen both say so.
  - Accounts created before this feature have no backup. Privacy and Data asks those users to set a passphrase.
- **Secrets.** The OpenAI key exists only in `functions/.secret.local` (git-ignored) for the emulator, or in Secret Manager once deployed. It never ships in the app and is never committed.
- **Analytics and Crashlytics** get no user text:
  - Analytics receives only the 8 feature events in `AppEvent`, with no parameters.
  - Crash reports carry the error type and stack trace; the message is removed (`ScrubbedError`), because messages can quote user input.
  - Both are turned off outside the production build.

## Data model (Firestore)

| Path | Contents | Written by |
|---|---|---|
| `users/{uid}` | `timezone`, `aiConsent {prompts, insights, insightsModel, insightsPaused}`, timestamps | app |
| `users/{uid}/moods/{yyyy-MM-dd}` | `score` 1–5, `tags`, `localDate`, `timezone`, optional `noteCiphertext` + `noteIv` | app |
| `users/{uid}/entries/{id}` | `ciphertext`, `iv`, `tags`, `localDate`, `version`, optional `moodRef` | app |
| `users/{uid}/insights/{date}_{key}` | prompt feedback (helpful / not helpful), derived from scores and tags only | app |
| `users/{uid}/savedResources/{id}` | `savedAt` | app |
| `users/{uid}/settings/reminders` | goal, times, days, quiet hours, cap (1–2), timezone, device tokens | app |
| `users/{uid}/settings/keyBackup` | `kdf`, `iterations`, `salt`, `iv`, `wrappedKey` | app |
| `users/{uid}/reminderLog/{date_HHmm}` | sent or suppressed, with the reason | `sendReminders` only |
| `resources/{id}` | cited resources (optional overrides of the bundled copy) | console only |

Composite indexes (`firestore.indexes.json`) cover entries by `localDate` and by tag + `localDate`, check-ins by `localDate`, and a collection-group field override on `settings.enabled` for the scheduler.

## Main flows

- **Offline first.** Firestore persistence is on. A save returns `synced`, or `pendingSync` while offline, and the screens show "Saved offline". Journal edits carry a version number: a stale device can't overwrite newer text, and a conflict keeps the newest version plus a recovered-draft copy.
- **Reminders.** `sendReminders` runs every 15 minutes:
  - It decides each due slot in the user's own timezone: paused, quiet hours, goal met, the cap of 2 a day, auto-pause after 3 ignored reminders, or no device.
  - It writes the outcome to `reminderLog` with `create()`, so an overlapping run can't send twice, and prunes stale tokens.
  - The app's "Why did I get this?" view reads the log.
- **Wellness Insights.**
  - Analyzer A runs on the phone: VADER tone, tag triggers, weekday patterns and tag pairs, with an abstention threshold.
  - Analyzer B is opt-in and runs only when the user taps. The app redacts entries on the phone and sends them to `analyzeWellnessEntries`. The Function checks consent and crisis language again, calls OpenAI with a strict JSON schema, and filters every card.
  - B's cards are kept in memory only, so no text derived from the journal is ever stored in Firestore.
  - See [AI_FEATURE.md](AI_FEATURE.md).
- **Export.** The JSON is built on the phone, because only the phone can decrypt it, and handed to the share sheet. It contains:
  - entries and notes, decrypted;
  - check-ins, insights, saved resources, reminder settings (without device tokens) and the reminder log.

  The wrapped key is never exported.
- **Delete all data.** The user types DELETE, and the app calls `deleteMyAccount`:
  - It runs `recursiveDelete` on `users/{uid}`, then deletes the Auth user.
  - It is idempotent: a retry after a partial failure finishes without errors.
  - Without Functions (see below), the app deletes its own documents, then the profile, then the Auth user. It checks for a recent sign-in first, so the data is never deleted while the account itself can't be.
  - Either way, the phone then forgets its key and app lock, and signs out.
- **Remote Config** holds `insights_model_enabled` (the client kill switch for Analyzer B), `wellness_min_score` and `wellness_min_entries`. Values out of range fall back to the evaluated defaults.

## Deviations from the proposal

| Proposal | Built | Why |
|---|---|---|
| Cloud Storage for attachments and exports | **No Storage.** Export is generated on the phone and shared; deletion covers Firestore and Auth | New projects need the Blaze plan for Storage, and the team chose not to upgrade. Export on the phone is also more private, because the server can't decrypt entries anyway |
| Functions deployed (scheduler, cascade delete, model proxy) | **Built and tested on the Emulator Suite only; not deployed** | Deploying Functions needs Blaze. The production build falls back: deletion runs from the app, and Analyzer B is switched off (Remote Config, plus the server kill switch `INSIGHTS_MODEL_ENABLED`). Push delivery can be shown with a test message from the Firebase console |
| Gemini through Vertex AI | **OpenAI** (Chat Completions with a strict `json_schema`) | Team decision. The proxy, redaction, consent, crisis and safety design is unchanged |
| Data export as a Cloud Function | Export on the phone | Entries are encrypted on the phone, so a server-side export could only return ciphertext |
| `resources` seeded in Firestore | Bundled `assets/resources/resources.json`, with Firestore overrides by id | `resources` is read-only to clients. The bundled copy works offline and on first launch |
| Model insights stored as Insight documents | Analyzer B cards stay in memory | No text derived from the journal leaves the phone except the redacted request |

## Running locally

```sh
flutter pub get
npm ci --prefix functions && npm --prefix functions run build
firebase emulators:start --project demo-mental-zen   # Auth 9099, Firestore 18080, Functions 5001
flutter run                                           # Android emulator: 10.0.2.2
# Physical phone over USB:
adb reverse tcp:9099 tcp:9099; adb reverse tcp:18080 tcp:18080; adb reverse tcp:5001 tcp:5001
flutter run --dart-define=EMULATOR_HOST=127.0.0.1
# Real Firebase project (mental-zen-desihackers):
flutter run --dart-define=MENTAL_ZEN_PRODUCTION=true
```

A pass of the reminder scheduler on the emulator: `npm --prefix functions run reminders:run -- --at 2026-12-10T14:00:00Z`. The Functions emulator doesn't fire scheduled functions by itself, so this script stands in for the timer; deliveries are printed rather than pushed.

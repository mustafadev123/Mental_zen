# Firebase setup

| | Value |
|---|---|
| Project | `mental-zen-desihackers` (`.firebaserc`), on the Spark plan |
| Services in use | Authentication (email/password, Google), Cloud Firestore, Cloud Messaging, Remote Config, Analytics, Crashlytics |
| Not used | Cloud Storage. Functions are not deployed (both need Blaze) |

`lib/firebase_options.dart` and `android/app/google-services.json` were generated with `flutterfire configure`. Never commit service-account JSON files, keystores, `functions/.env` or `functions/.secret.local`.

## Local emulators (the default for debug builds)

```powershell
npm --prefix functions ci
npm --prefix functions run build
firebase emulators:start --project demo-mental-zen --only auth,firestore,functions
```

- Ports: Auth 9099, Firestore 18080, Functions 5001, UI 4000.
- The `demo-` project ID means the emulators never touch real resources.
- Java 21 is required.

## Secrets for Analyzer B (OpenAI)

1. Copy `functions/.secret.local.example` to `functions/.secret.local`, then set `OPENAI_API_KEY=...`.
2. Copy `functions/.env.example` to `functions/.env`, then set `OPENAI_MODEL` (for example `gpt-4o-mini`). `INSIGHTS_MODEL_ENABLED=true` turns the model on.

Both files are gitignored. The emulator loads them automatically. In production, the key would be set with `firebase functions:secrets:set OPENAI_API_KEY`.

## Remote Config (production)

Create these parameters in the console. If a value is missing or out of range, the app falls back to its defaults.

| Key | Type | Default | Meaning |
|---|---|---|---|
| `insights_model_enabled` | boolean | `true` | Kill switch for Analyzer B. Set it to `false` while Functions aren't deployed |
| `wellness_min_score` | number | `0.425` | Analyzer A's abstention threshold (tuned on the dev split) |
| `wellness_min_entries` | number | `6` | Minimum entries before Analyzer A shows anything |

## Deploying rules

The rules changed in the final phase: the key backup, profile delete and reminder log delete. Deploy them with:

```powershell
firebase deploy --only firestore:rules,firestore:indexes --project mental-zen-desihackers
```

## Running the production build

```powershell
flutter run --dart-define=MENTAL_ZEN_PRODUCTION=true
```

In production:
- **Account deletion** runs from the app, because the `deleteMyAccount` Function isn't deployed. It asks the user to sign in again first if their last sign-in wasn't recent.
- **Reminders** can be shown with a test message from the Messaging console.

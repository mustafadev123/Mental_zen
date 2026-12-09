# Firebase Setup

Firebase configuration is project-specific and has not been fabricated.

## Prerequisites

Use a team member's authorized Google account.

```powershell
npm install --global firebase-tools
dart pub global activate flutterfire_cli
firebase login
flutterfire configure
```

If the team already knows the Firebase project ID, use:

```powershell
flutterfire configure --project=<firebase-project-id> `
  --platforms=android,ios,web
firebase use --add
```

FlutterFire writes `lib/firebase_options.dart` and platform registration files.
Do not commit private service-account JSON files or signing credentials.

## Local Emulators

From the repository root:

```powershell
npm --prefix functions install
npm --prefix functions run build
firebase emulators:start
```

The emulator UI is normally available at `http://localhost:4000`.

## Security Rules

Deploy rules only after reviewing them with the team:

```powershell
firebase deploy --only firestore:rules,storage:rules,firestore:indexes
```

Ordinary clients can only access their own `users/{uid}` data. Resource
documents are read-only. Reminder logs and insight records are server/client
write-protected according to the implementation status of each milestone.

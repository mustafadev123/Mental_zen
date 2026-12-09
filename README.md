# Mental Zen

Mental Zen is a graduate-level mental wellness journal developed by Desi
Hackers for CSC 6360 - Mobile Application Development.

## Features

- Dark-first Material 3 interface with responsive mobile and wide layouts
- Authentication-aware navigation and explicit Firebase setup state
- Mood validation and one-document-per-day local persistence foundation
- AES-256-GCM journal encryption primitive
- Deterministic 14-day reflective prompt engine and crisis safety filter
- 988, NIMH, and NIH wellness resources
- Quiet-hours and reminder policy foundations
- Firebase emulator configuration and owner-only security rules
- Functional local mood check-in and encrypted journal screens

## Technology

- Flutter 3.50.2 / Dart 3.14.2
- Riverpod
- Firebase packages
- AES-GCM through `cryptography`
- `flutter_secure_storage`
- `fl_chart`

## Run

```powershell
flutter pub get
flutter run -d chrome
```

Private features remain gated until an authorized team member generates
`lib/firebase_options.dart` using FlutterFire.

## Testing

```powershell
flutter analyze
flutter test
flutter test test/domain test/core test/auth_gate_test.dart test/widget_test.dart
flutter test --coverage
```

## Team

- Muhammad Mustufa
- Praneeth Shankar Ravuri
- Team: Desi Hackers

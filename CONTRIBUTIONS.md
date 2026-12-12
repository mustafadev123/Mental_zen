# Contributions

Team **Desi Hackers**: Muhammad Mustufa and Praneeth Shankar Ravuri.

This summary is based on the commit history of `main` (`git log main`), plus the evaluation work that happened outside the code. How AI tools were used is described separately in [AI_DISCLOSURE.md](AI_DISCLOSURE.md).

## Summary

| | Praneeth Shankar Ravuri | Muhammad Mustufa |
|---|---|---|
| Commits on `main` | 20 (2026-12-09) | 25 (2026-11-20 to 2026-12-11) |
| Main focus | Project foundation: architecture, Firebase setup, navigation, first versions of the core features, CI | Feature screens to the proposal's layouts, Firebase backend and rules, Wellness Insights and its evaluation, testing on a device, deployment |

## Praneeth Shankar Ravuri

- **Project setup:** created the Flutter app and its platform folders, added the dependencies and the clean-architecture layout (`lib/domain`, `lib/data`, `lib/core`, `lib/features`), and scaffolded the AI module.
- **Firebase foundation:** configured the emulators and the first security setup, and kept generated Functions files out of git.
- **Navigation and auth:** built the responsive main navigation shell, the auth boundary and auth-aware navigation, and a Firebase-aware entry point with the first sign-in screens.
- **First feature versions:** mood validation, on-device encryption and the first reflective prompt engine; local mood check-in and encrypted journal screens; foundations for wellness resources and the reminder policy.
- **Tests and docs:** domain and widget tests, including wellness edge cases; the first project documentation and Flutter CI; the development checklist and verification reports.

## Muhammad Mustufa

- **Design and app shell:** applied the wireframe theme, set up the Riverpod providers and app routing.
- **Accounts and security:** sign-in, Google sign-in, onboarding and the user profile; app lock with fingerprint and PIN; connected the app to the Firebase project `mental-zen-desihackers` and removed Cloud Storage, which wasn't needed.
- **Core features, to the proposal's screens:**
  - journal and mood data stored in Firestore with on-device encryption;
  - the mood check-in sheet;
  - the journal list and editor, with conflict recovery;
  - the reflective prompt engine fixed to the spec, and the Today screen;
  - Insights (trends, mood by tag, insight detail);
  - Resources and Crisis Support (saved items, offline content);
  - reminders with an FCM scheduler and delivery log.
- **Wellness Insights (Master's feature):** the on-device Analyzer A, the optional AI Analyzer B through Cloud Functions, the evaluation tool and its threshold tuning, and the Analyzer B run.
- **Privacy and operations:** key recovery, data export and deletion, telemetry, Firestore rules and their tests, and CI updates.
- **Release:** end-to-end testing on a physical phone and fixes for what it found; deployed the Firestore rules and set up Remote Config.
- **Docs:** final project report, AI feature write-up, testing notes, demo script and submission checklist.

## Shared work

- **Annotation:** Muhammad Mustufa (annotator A) and Praneeth Shankar Ravuri (annotator B) each labeled all 150 evaluation entries independently, which gives the Cohen's κ in [evaluation/wellness/report.md](evaluation/wellness/report.md).
- **External raters:** Greena, Anuradha and Noah, none of whom built the analyzers, gave the blind usefulness ratings for the reflective prompts and for Wellness Insights.

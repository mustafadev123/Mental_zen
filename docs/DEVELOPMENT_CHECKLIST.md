# Mental Zen Development Checklist

Milestones are completed and reviewed one at a time. Stop for team review and
commit approval after each milestone; do not begin the next milestone until
the current changes have been reviewed and committed by the team.

- [x] 1. Initialize Mental Zen Flutter project and establish the welcome screen.
- [x] 2. Add feature-appropriate dependencies and establish clean architecture.
- [ ] 3. Configure Firebase services, local emulators, and security rules.
- [ ] 4. Implement the responsive Material 3 theme and application navigation.
- [ ] 5. Implement authentication and first-run onboarding.
- [ ] 6. Implement optional biometric/PIN app lock and lifecycle behavior.
- [ ] 7. Implement daily mood check-ins and date/timezone handling.
- [ ] 8. Implement AES-GCM encrypted journal CRUD.
- [ ] 9. Implement journal autosave, offline drafts, and conflict recovery.
- [ ] 10. Implement the deterministic reflective prompt engine and safety fallback.
- [ ] 11. Implement wellness insights and charts with missing-data handling.
- [ ] 12. Implement cited wellness resources and crisis support.
- [ ] 13. Implement consent-based notifications and reminder policies.
- [ ] 14. Implement the graduate-level wellness analyzer comparison.
- [ ] 15. Implement privacy controls, authorized export, and account deletion.
- [ ] 16. Implement the fixed-prompt baseline and held-out AI evaluation suite.
- [ ] 17. Add automated test coverage, emulator tests, and CI workflows.
- [ ] 18. Finalize architecture, security, testing, user, and submission documentation.

## Initial Audit

- Flutter project already exists in the repository root.
- Flutter 3.50.2 and Dart 3.14.2 are installed.
- Git history and the `origin` remote are present and must be preserved.
- No proposal or acknowledgment PDF files were found in the workspace during
  the initial audit.
- Firebase configuration is not present; Firebase-dependent setup will require
  team-provided project access and FlutterFire configuration at milestone 3.
- Firebase and platform plugins are dependencies only at this stage; Firebase
  initialization is intentionally deferred until milestone 3.

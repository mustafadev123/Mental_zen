# Demo script (about 10 minutes)

**Setup:**
- Emulators are running (`./start-development.ps1`, or the commands in the README).
- The app is running on an Android emulator, or on a phone over USB. For a phone:
  - run `adb reverse tcp:9099 tcp:9099`, then the same for 18080 and 5001;
  - run the app with `flutter run --dart-define=EMULATOR_HOST=127.0.0.1`.
- `npm --prefix functions run demo:seed` creates the demo account with about 3 weeks of synthetic data:
  - sign in as `alex.demo@mentalzen.test` with password `DemoPass123!`;
  - the recovery passphrase is `calm river morning`;
  - the first sign-in on a device shows the restore step, which is worth showing in the demo.

1. **Sign up and onboarding (1 min):** create an account, set the recovery passphrase, and point out the warning. Skip the app lock, or turn it on to show the PIN.
2. **Today (1.5 min):**
   - Make a check-in with a mood, tags and a note, and show the completion animation.
   - Switch to the seeded account (Alex) to show the reflective prompt, **Why?** (its basis), and feedback.
3. **Journal (1.5 min):**
   - Write an entry and show the autosave status.
   - Open the Firestore emulator UI and show the body is ciphertext.
4. **Insights (2 min):**
   - The chart with gaps, mood by tag and insight detail.
   - Turn on Wellness Insights: the consent screen, then the on-device cards. Then **Ask the AI model** (with the key set) and show the redaction note.
5. **Safety (1 min):** type a crisis phrase in a note. Prompts and insights pause, and crisis support appears.
6. **Resources and reminders (1 min):**
   - Save a resource and open crisis support.
   - Set a reminder with quiet hours.
   - Run `npm --prefix functions run reminders:run` and show the delivery log.
7. **Privacy (1.5 min):**
   - Export as JSON and show the file.
   - Delete all data: type `DELETE`, and show the user is gone from the emulator.
   - Sign in on a "new device" (clear app data) to show passphrase restore.
8. **Engineering (30 s):** a green CI run, and the two evaluation reports.

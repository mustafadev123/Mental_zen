# Demo script (about 10 minutes)

**Setup:**
- Emulators are running (`./start-development.ps1`, or the commands in the README).
- The app is running on an Android emulator.
- A second account with 10+ seeded check-ins and entries is ready for the insights part.

1. **Sign up and onboarding (1 min):** create an account, set the recovery passphrase, and point out the warning. Skip the app lock, or turn it on to show the PIN.
2. **Today (1.5 min):**
   - Make a check-in with a mood, tags and a note, and show the completion animation.
   - Switch to the seeded account to show the reflective prompt, **Why?** (its basis), and feedback.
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

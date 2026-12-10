# Security and privacy

## Journal encryption

- **Encryption:** journal bodies and check-in notes are encrypted on the phone with AES-256-GCM before they reach Firestore. Each one uses a fresh 12-byte nonce, and the tag authenticates it. Firestore stores only the ciphertext.
- **The key:** each account has its own 256-bit key, kept in platform secure storage (Keychain or Keystore) under `mental_zen_journal_key_v1_<uid>`. The app never replaces a missing key without asking.
- **The recovery passphrase:**
  - Set during onboarding, or from Privacy for older accounts.
  - PBKDF2-HMAC-SHA256 (150,000 iterations, 16-byte random salt), run off the UI thread, turns it into a key that wraps the journal key with AES-GCM.
  - Only the wrapped key, salt, nonce and parameters are stored, at `users/{uid}/settings/keyBackup`. Neither the passphrase nor the plain key ever leaves the phone.
- **On a new device:** the user enters the passphrase to restore the key. A wrong passphrase fails the GCM authentication check and changes nothing.
- **A forgotten passphrase:** "Start over" makes a new key. Older entries stay unreadable for good, the app warns about this first, and the export marks them `unreadable`.

## Firestore rules

([firestore.rules](firestore.rules); 36 emulator tests in [firestore-tests/](firestore-tests/))

- Users can read and write only under their own `users/{uid}`. Every collection checks its fields, types and sizes, and requires `request.time` timestamps.
- `keyBackup` accepts only the expected KDF and algorithm names, iteration bounds and exact encoded sizes.
- The reminder delivery log can be written only by the server. Owners can read it and delete it.
- The shared resource catalog is read-only.
- There is no Cloud Storage; the app stores no files.

## Server and secrets

- **Functions:** they check the caller's identity, and the Wellness Insights function also checks consent on the server.
- **The OpenAI key:**
  - It is a Functions secret: `functions/.secret.local` locally, Secret Manager in production. It is never shipped in the app or committed (`*.local` and `.env` are gitignored).
  - Only redacted text is sent, after the user opts in. The Function refuses requests that still look personal.
  - Crisis text is never sent; the phone and the server both check for it.
- **Account deletion:**
  - The `deleteMyAccount` Function recursively deletes `users/{uid}` and then the Auth user. It can safely be retried.
  - Without Functions (no Blaze plan), the app deletes on the phone instead. It asks the user to sign in again first if they last signed in more than a few minutes ago.

## Telemetry

- In production, Analytics logs only 8 named events, with no parameters and no text.
- Crashlytics receives the error type only, with no message and no journal content.
- Debug and emulator builds turn both off.

## Reporting

Report problems privately to the team (see [README.md](README.md)). Do not open public issues for security problems.

# Security

Journal text uses AES-256-GCM with a unique nonce and authentication tag.
The key is account-scoped and intended for platform secure storage. Loss of
secure storage means existing ciphertext cannot be decrypted; the app must
never silently replace a missing key.

Firestore owner-only rules and Storage owner-only rules deny cross-account
access. Server-controlled reminder and insight collections reject client writes.

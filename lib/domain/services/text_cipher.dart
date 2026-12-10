/// Encrypted text as stored in Firestore (Section 8): base64 ciphertext with
/// the authentication tag appended, and the base64 IV (nonce).
class SealedText {
  const SealedText({required this.ciphertext, required this.iv});

  final String ciphertext;
  final String iv;
}

/// Thrown when text cannot be decrypted on this device, e.g. the key is
/// missing (new device) or the data was altered.
class DecryptionException implements Exception {
  const DecryptionException();
}

/// Client-side encryption for journal bodies and mood notes. [context] is
/// bound into the ciphertext (AES-GCM associated data), so ciphertext copied
/// onto another document fails to decrypt.
abstract interface class TextCipher {
  Future<SealedText> seal(String plaintext, {required String context});
  Future<String> open(SealedText sealed, {required String context});
}

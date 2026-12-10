import 'dart:convert';
import 'dart:math';

import 'package:cryptography/cryptography.dart';

class PinHash {
  const PinHash({
    required this.hash,
    required this.salt,
    required this.iterations,
  });

  final String hash;
  final String salt;
  final int iterations;
}

/// Salted PBKDF2-HMAC-SHA256 for the app lock PIN. The PIN itself is never
/// stored.
class PinHasher {
  const PinHasher({this.iterations = 60000});

  final int iterations;

  Future<PinHash> hash(String pin) async {
    final random = Random.secure();
    final salt = List<int>.generate(16, (_) => random.nextInt(256));
    final derived = await _derive(pin, salt, iterations);
    return PinHash(
      hash: base64Encode(derived),
      salt: base64Encode(salt),
      iterations: iterations,
    );
  }

  Future<bool> verify(
    String pin, {
    required String hash,
    required String salt,
    required int iterations,
  }) async {
    final derived = await _derive(pin, base64Decode(salt), iterations);
    return _constantTimeEquals(derived, base64Decode(hash));
  }

  static Future<List<int>> _derive(
    String pin,
    List<int> salt,
    int iterations,
  ) async {
    final pbkdf2 = Pbkdf2(
      macAlgorithm: Hmac.sha256(),
      iterations: iterations,
      bits: 256,
    );
    final key = await pbkdf2.deriveKey(
      secretKey: SecretKey(utf8.encode(pin)),
      nonce: salt,
    );
    return key.extractBytes();
  }

  static bool _constantTimeEquals(List<int> a, List<int> b) {
    if (a.length != b.length) return false;
    var diff = 0;
    for (var i = 0; i < a.length; i++) {
      diff |= a[i] ^ b[i];
    }
    return diff == 0;
  }
}

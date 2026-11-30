import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';

/// PBKDF2-HMAC-SHA256 verifier for offline sign-in, stored as
/// `pbkdf2$<iterations>$<salt b64>$<hash b64>`.
class OfflinePasswordHash {
  static const iterations = 20000;

  static String create(String password, {Random? random}) {
    final rng = random ?? Random.secure();
    final salt = Uint8List.fromList(List.generate(16, (_) => rng.nextInt(256)));
    final hash = _pbkdf2(password, salt, iterations);
    return 'pbkdf2\$$iterations\$${base64Encode(salt)}\$${base64Encode(hash)}';
  }

  static bool verify(String password, String stored) {
    final parts = stored.split(r'$');
    if (parts.length != 4 || parts[0] != 'pbkdf2') return false;
    final rounds = int.tryParse(parts[1]);
    if (rounds == null || rounds < 1 || rounds > 1000000) return false;
    try {
      final salt = base64Decode(parts[2]);
      final expected = base64Decode(parts[3]);
      final actual = _pbkdf2(password, salt, rounds);
      if (actual.length != expected.length) return false;
      var diff = 0;
      for (var i = 0; i < actual.length; i++) {
        diff |= actual[i] ^ expected[i];
      }
      return diff == 0;
    } on FormatException {
      return false;
    }
  }

  /// One 32-byte block of PBKDF2 (RFC 8018) with HMAC-SHA256.
  static List<int> _pbkdf2(String password, List<int> salt, int rounds) {
    final hmac = Hmac(sha256, utf8.encode(password));
    var u = hmac.convert([...salt, 0, 0, 0, 1]).bytes;
    final out = List<int>.from(u);
    for (var i = 1; i < rounds; i++) {
      u = hmac.convert(u).bytes;
      for (var j = 0; j < out.length; j++) {
        out[j] ^= u[j];
      }
    }
    return out;
  }
}

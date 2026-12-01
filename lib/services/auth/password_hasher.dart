import 'dart:math';

import 'package:cryptography/cryptography.dart';
import 'package:flutter/foundation.dart';

import '../../core/constants/auth_settings.dart';

/// Resultado armazenável do hash; a senha original nunca é persistida.
class PasswordDigest {
  const PasswordDigest({
    required this.hash,
    required this.salt,
    required this.iterations,
  });

  final String hash;
  final String salt;
  final int iterations;
}

/// Deriva e confere senhas com PBKDF2-HMAC-SHA256 e salt aleatório por conta.
class PasswordHasher {
  PasswordHasher({int iterations = AuthSettings.passwordHashIterations})
    : _iterations = iterations {
    if (iterations < 1 ||
        iterations > AuthSettings.maximumPasswordHashIterations) {
      throw ArgumentError.value(
        iterations,
        'iterations',
        'Must be between 1 and '
            '${AuthSettings.maximumPasswordHashIterations}.',
      );
    }
  }

  final int _iterations;

  Future<PasswordDigest> hash(String password) async {
    final secureRandom = Random.secure();
    final salt = List<int>.generate(
      AuthSettings.passwordSaltLengthBytes,
      (_) => secureRandom.nextInt(256),
    );
    final hash = await _derive(password, salt, _iterations);

    return PasswordDigest(
      hash: _encodeHex(hash),
      salt: _encodeHex(salt),
      iterations: _iterations,
    );
  }

  Future<bool> verify({
    required String password,
    required String expectedHash,
    required String salt,
    required int iterations,
  }) async {
    if (iterations < 1 ||
        iterations > AuthSettings.maximumPasswordHashIterations) {
      throw const FormatException(
        'Stored password iteration count is invalid.',
      );
    }

    final expected = _decodeHex(expectedHash);
    final decodedSalt = _decodeHex(salt);
    if (expected.length != AuthSettings.passwordHashLengthBits ~/ 8 ||
        decodedSalt.length != AuthSettings.passwordSaltLengthBytes) {
      throw const FormatException('Stored password digest is malformed.');
    }

    final actual = await _derive(password, decodedSalt, iterations);
    return _constantTimeEquals(actual, expected);
  }

  Future<List<int>> _derive(String password, List<int> salt, int iterations) {
    return compute(_derivePasswordInBackground, {
      'password': password,
      'salt': salt,
      'iterations': iterations,
    }, debugLabel: 'fightbet-password-hash');
  }

  static bool _constantTimeEquals(List<int> first, List<int> second) {
    if (first.length != second.length) return false;

    // Compara todos os bytes para não encerrar no primeiro byte diferente.
    var difference = 0;
    for (var index = 0; index < first.length; index++) {
      difference |= first[index] ^ second[index];
    }
    return difference == 0;
  }

  static String _encodeHex(List<int> bytes) {
    return bytes.map((byte) => byte.toRadixString(16).padLeft(2, '0')).join();
  }

  static List<int> _decodeHex(String value) {
    if (value.isEmpty || value.length.isOdd) {
      throw const FormatException('Stored cryptographic value is malformed.');
    }

    return [
      for (var index = 0; index < value.length; index += 2)
        int.parse(value.substring(index, index + 2), radix: 16),
    ];
  }
}

Future<List<int>> _derivePasswordInBackground(Map<String, Object> input) async {
  final algorithm = Pbkdf2.hmacSha256(
    iterations: input['iterations']! as int,
    bits: AuthSettings.passwordHashLengthBits,
  );
  final key = await algorithm.deriveKeyFromPassword(
    password: input['password']! as String,
    nonce: input['salt']! as List<int>,
  );
  return key.extractBytes();
}

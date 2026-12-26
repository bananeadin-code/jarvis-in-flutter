import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';

final _random = Random.secure();

const _codeAlphabet = '23456789ABCDEFGHJKMNPQRSTVWXYZ';

String generateToken(String prefix, {int bytes = 32}) {
  final raw = List<int>.generate(bytes, (_) => _random.nextInt(256));
  return '$prefix${base64Url.encode(raw).replaceAll('=', '')}';
}

String generatePairingCode({int length = 8}) {
  final chars = List.generate(
    length,
    (_) => _codeAlphabet[_random.nextInt(_codeAlphabet.length)],
  );
  return chars.join();
}

String normalizePairingCode(String code) {
  return code.toUpperCase().replaceAll(RegExp('[^0-9A-Z]'), '');
}

String formatPairingCode(String code) {
  final half = code.length ~/ 2;
  return '${code.substring(0, half)}-${code.substring(half)}';
}

String hashSecret(String secret) {
  return sha256.convert(utf8.encode(secret)).toString();
}

bool constantTimeEquals(String a, String b) {
  final left = utf8.encode(hashSecret(a));
  final right = utf8.encode(hashSecret(b));
  var difference = 0;
  for (var i = 0; i < left.length; i++) {
    difference |= left[i] ^ right[i];
  }
  return difference == 0;
}

String generateId() {
  final raw = List<int>.generate(8, (_) => _random.nextInt(256));
  return raw.map((byte) => byte.toRadixString(16).padLeft(2, '0')).join();
}

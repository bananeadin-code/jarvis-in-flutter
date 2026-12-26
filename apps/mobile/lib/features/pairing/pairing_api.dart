import 'dart:async';
import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;

import '../../core/credentials.dart';

class PairingException implements Exception {
  const PairingException(this.message);

  final String message;

  @override
  String toString() => message;
}

class PairingApi {
  PairingApi({http.Client? client}) : _client = client ?? http.Client();

  final http.Client _client;

  Future<Credentials> pair({
    required Uri brainUrl,
    required String code,
    required String deviceName,
  }) async {
    final http.Response response;
    try {
      response = await _client
          .post(
            brainUrl.resolve('/pair'),
            headers: {'content-type': 'application/json'},
            body: jsonEncode({'code': code, 'deviceName': deviceName}),
          )
          .timeout(const Duration(seconds: 15));
    } on Exception {
      throw const PairingException(
        'No pude conectar con el Brain. Revisa la dirección y que Tailscale '
        'esté activo.',
      );
    }

    switch (response.statusCode) {
      case 201:
        final json = jsonDecode(response.body) as Map<String, Object?>;
        return Credentials(
          brainUrl: brainUrl,
          token: json['token']! as String,
          deviceName: deviceName,
        );
      case 401:
        throw const PairingException('El código no es válido o ya venció.');
      case 400:
        throw const PairingException('Revisa el código y el nombre.');
      default:
        throw PairingException(
          'El Brain respondió con un error (${response.statusCode}).',
        );
    }
  }
}

final pairingApiProvider = Provider<PairingApi>((ref) => PairingApi());

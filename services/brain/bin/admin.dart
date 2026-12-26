import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:jarvis_brain/jarvis_brain.dart';

Future<void> main(List<String> args) async {
  final config = Config.fromEnvironment();
  final adminToken = config.adminToken;
  if (adminToken == null || adminToken.isEmpty) {
    stderr.writeln('Falta la variable JARVIS_ADMIN_TOKEN');
    exit(64);
  }
  final base = Uri.parse(config.brainUrl);
  final headers = {'authorization': 'Bearer $adminToken'};
  final client = http.Client();

  try {
    switch (args) {
      case ['pair']:
        final response = await client.post(
          base.resolve('/admin/pairing-codes'),
          headers: headers,
        );
        final body = _decode(response);
        stdout.writeln('Código de emparejamiento: ${body['code']}');
        stdout.writeln('Vence en ${body['expiresInSeconds']} segundos.');
      case ['devices']:
        final response = await client.get(
          base.resolve('/admin/devices'),
          headers: headers,
        );
        final devices = _decode(response)['devices'] as List<Object?>;
        if (devices.isEmpty) {
          stdout.writeln('No hay dispositivos emparejados.');
        }
        for (final device in devices.whereType<Map<String, Object?>>()) {
          stdout.writeln(
            '${device['id']}  ${device['name']}  ${device['createdAt']}',
          );
        }
      case ['revoke', final id]:
        final response = await client.delete(
          base.resolve('/admin/devices/${Uri.encodeComponent(id)}'),
          headers: headers,
        );
        if (response.statusCode == 204) {
          stdout.writeln('Dispositivo $id revocado.');
        } else {
          _decode(response);
        }
      default:
        stderr.writeln(
          'Uso: dart run bin/admin.dart pair | devices | revoke <id>',
        );
        exit(64);
    }
  } finally {
    client.close();
  }
}

Map<String, Object?> _decode(http.Response response) {
  if (response.statusCode >= 300) {
    stderr.writeln('Error ${response.statusCode}: ${response.body}');
    exit(1);
  }
  return jsonDecode(response.body) as Map<String, Object?>;
}

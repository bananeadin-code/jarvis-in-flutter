import 'dart:async';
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
      case ['spotify-login']:
        final response = await client.post(
          base.resolve('/admin/spotify/login'),
          headers: headers,
        );
        final body = _decode(response);
        final redirect = Uri.parse(body['redirectUri']! as String);
        stdout
          ..writeln('Abre este enlace en el navegador y acepta los permisos:')
          ..writeln()
          ..writeln(body['url'])
          ..writeln()
          ..writeln(
            'Si el navegador está en otro equipo, al terminar copia la '
            'dirección completa de la página a la que te llevó y pégala aquí.',
          );
        final callback = await _waitForCallback(redirect);
        final error = callback.queryParameters['error'];
        if (error != null) {
          stderr.writeln('Spotify rechazó la vinculación: $error');
          exit(1);
        }
        final result = await client.post(
          base.resolve('/admin/spotify/callback'),
          headers: {...headers, 'content-type': 'application/json'},
          body: jsonEncode({
            'code': callback.queryParameters['code'],
            'state': callback.queryParameters['state'],
          }),
        );
        _decode(result);
        stdout.writeln('Spotify quedó vinculado al Brain.');
      case ['spotify-status']:
        final response = await client.get(
          base.resolve('/admin/spotify'),
          headers: headers,
        );
        final body = _decode(response);
        stdout.writeln(
          body['configured'] != true
              ? 'Spotify no está configurado: falta SPOTIFY_CLIENT_ID.'
              : body['linked'] == true
              ? 'Spotify está vinculado.'
              : 'Spotify está configurado pero sin vincular.',
        );
      case ['spotify-logout']:
        final response = await client.delete(
          base.resolve('/admin/spotify'),
          headers: headers,
        );
        if (response.statusCode == 204) {
          stdout.writeln('Spotify desvinculado.');
        } else {
          _decode(response);
        }
      default:
        stderr.writeln(
          'Uso: dart run bin/admin.dart pair | devices | revoke <id> | '
          'spotify-login | spotify-status | spotify-logout',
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

Future<Uri> _waitForCallback(Uri redirect) async {
  final done = Completer<Uri>();
  HttpServer? server;
  if (redirect.host == '127.0.0.1' || redirect.host == 'localhost') {
    try {
      server = await HttpServer.bind(
        InternetAddress.loopbackIPv4,
        redirect.port,
      );
      server.listen((request) async {
        if (request.uri.path != redirect.path) {
          request.response.statusCode = HttpStatus.notFound;
          await request.response.close();
          return;
        }
        request.response.headers.contentType = ContentType.html;
        request.response.write(
          '<meta charset="utf-8"><p>Listo. Ya puedes cerrar esta pestaña y '
          'volver a la terminal.</p>',
        );
        await request.response.close();
        if (!done.isCompleted) {
          done.complete(request.requestedUri);
        }
      });
    } on SocketException {
      stderr.writeln(
        'No pude escuchar en el puerto ${redirect.port}; pega la dirección.',
      );
    }
  }
  final lines = stdin
      .transform(utf8.decoder)
      .transform(const LineSplitter())
      .listen((line) {
        final uri = Uri.tryParse(line.trim());
        final params = uri?.queryParameters ?? const {};
        if ((params.containsKey('code') || params.containsKey('error')) &&
            !done.isCompleted) {
          done.complete(uri);
        }
      });
  try {
    return await done.future.timeout(const Duration(minutes: 10));
  } finally {
    await lines.cancel();
    await server?.close(force: true);
  }
}

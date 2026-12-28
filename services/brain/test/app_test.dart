import 'dart:convert';
import 'dart:io';

import 'package:jarvis_brain/jarvis_brain.dart';
import 'package:shelf/shelf.dart';
import 'package:test/test.dart';

const adminToken = 'admin-de-prueba';

void main() {
  late Directory temp;
  late Handler app;

  setUp(() async {
    temp = await Directory.systemTemp.createTemp('jarvis_app_');
    app = buildApp(
      registry: DeviceRegistry(File('${temp.path}/devices.json')),
      adminToken: adminToken,
    );
  });

  tearDown(() async {
    await temp.delete(recursive: true);
  });

  Future<Response> send(
    String method,
    String path, {
    String? token,
    Object? body,
  }) {
    return Future.value(
      app(
        Request(
          method,
          Uri.parse('http://localhost$path'),
          headers: {if (token != null) 'authorization': 'Bearer $token'},
          body: body == null ? null : jsonEncode(body),
        ),
      ),
    );
  }

  Future<Map<String, Object?>> json(Response response) async {
    return jsonDecode(await response.readAsString()) as Map<String, Object?>;
  }

  Future<String> pairDevice() async {
    final code = await json(
      await send('POST', '/admin/pairing-codes', token: adminToken),
    );
    final paired = await send(
      'POST',
      '/pair',
      body: {'code': code['code'], 'deviceName': 'Galaxy A53'},
    );
    expect(paired.statusCode, 201);
    return (await json(paired))['token']! as String;
  }

  test('GET /health responde ok', () async {
    final response = await send('GET', '/health');
    expect(response.statusCode, 200);
    expect(response.headers['content-type'], 'application/json');
    expect(await json(response), {'status': 'ok'});
  });

  test('una ruta desconocida responde 404', () async {
    final response = await send('GET', '/no-existe');
    expect(response.statusCode, 404);
  });

  test('empareja un dispositivo y lo autentica en /me', () async {
    final token = await pairDevice();

    final me = await send('GET', '/me', token: token);

    expect(me.statusCode, 200);
    final device = (await json(me))['device']! as Map<String, Object?>;
    expect(device['name'], 'Galaxy A53');
    expect(device.containsKey('tokenHash'), isFalse);
  });

  test('rechaza /me sin token o con un token inválido', () async {
    expect((await send('GET', '/me')).statusCode, 401);
    expect((await send('GET', '/me', token: 'jdv_falso')).statusCode, 401);
  });

  test('rechaza un código incorrecto o una petición mal formada', () async {
    await send('POST', '/admin/pairing-codes', token: adminToken);

    final wrong = await send(
      'POST',
      '/pair',
      body: {'code': 'ZZZZ-ZZZZ', 'deviceName': 'atacante'},
    );
    final malformed = await send('POST', '/pair', body: {'code': 1});

    expect(wrong.statusCode, 401);
    expect(malformed.statusCode, 400);
  });

  test('protege las rutas de administración', () async {
    expect(
      (await send('POST', '/admin/pairing-codes', token: 'otro')).statusCode,
      403,
    );
    expect((await send('GET', '/admin/devices')).statusCode, 403);
  });

  test('desactiva la administración sin token de administrador', () async {
    final disabled = buildApp(
      registry: DeviceRegistry(File('${temp.path}/otros.json')),
    );
    final response = await disabled(
      Request(
        'POST',
        Uri.parse('http://localhost/admin/pairing-codes'),
        headers: {'authorization': 'Bearer cualquiera'},
      ),
    );
    expect(response.statusCode, 404);
  });

  test('lista y revoca dispositivos', () async {
    final token = await pairDevice();

    final list = await json(
      await send('GET', '/admin/devices', token: adminToken),
    );
    final devices = list['devices']! as List<Object?>;
    final id = (devices.single! as Map<String, Object?>)['id'];

    final revoked = await send(
      'DELETE',
      '/admin/devices/$id',
      token: adminToken,
    );

    expect(revoked.statusCode, 204);
    expect((await send('GET', '/me', token: token)).statusCode, 401);
  });

  test('Spotify sin configurar lo dice y no ofrece vincular', () async {
    expect(await json(await send('GET', '/admin/spotify', token: adminToken)), {
      'configured': false,
      'linked': false,
    });
    expect(
      (await send(
        'POST',
        '/admin/spotify/login',
        token: adminToken,
      )).statusCode,
      404,
    );
  });

  test('Spotify da el enlace de vinculación y valida el estado', () async {
    final spotify = SpotifyAuth(
      clientId: 'cliente',
      redirectUri: 'http://127.0.0.1:8888/callback',
      tokenFile: File('${temp.path}/spotify.json'),
    );
    app = buildApp(
      registry: DeviceRegistry(File('${temp.path}/devices.json')),
      adminToken: adminToken,
      spotify: spotify,
    );

    expect((await send('POST', '/admin/spotify/login')).statusCode, 403);
    final login = await json(
      await send('POST', '/admin/spotify/login', token: adminToken),
    );
    expect(login['url'], startsWith('https://accounts.spotify.com/authorize'));
    expect(login['redirectUri'], 'http://127.0.0.1:8888/callback');

    final wrong = await send(
      'POST',
      '/admin/spotify/callback',
      token: adminToken,
      body: {'code': 'codigo', 'state': 'otro'},
    );
    expect(wrong.statusCode, 400);
    expect((await json(wrong))['error'], 'invalid_state');
    expect(await json(await send('GET', '/admin/spotify', token: adminToken)), {
      'configured': true,
      'linked': false,
    });
  });
}

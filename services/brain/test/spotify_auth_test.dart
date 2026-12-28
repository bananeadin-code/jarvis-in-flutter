import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:jarvis_brain/jarvis_brain.dart';
import 'package:test/test.dart';

void main() {
  late Directory home;
  late File tokens;
  late DateTime now;
  late List<Map<String, String>> forms;
  late http.Response Function(Map<String, String> form) reply;

  SpotifyAuth auth() => SpotifyAuth(
    clientId: 'cliente',
    redirectUri: 'http://127.0.0.1:8888/callback',
    tokenFile: tokens,
    clock: () => now,
    client: MockClient((request) async {
      expect(request.url.toString(), 'https://accounts.spotify.com/api/token');
      final form = Uri.splitQueryString(request.body);
      forms.add(form);
      return reply(form);
    }),
  );

  http.Response granted(String access, {String? refresh, int expires = 3600}) =>
      http.Response(
        jsonEncode({
          'access_token': access,
          'expires_in': expires,
          'refresh_token': ?refresh,
          'scope': 'user-read-playback-state',
        }),
        200,
      );

  setUp(() {
    home = Directory.systemTemp.createTempSync('jarvis-spotify-');
    tokens = File('${home.path}/spotify.json');
    now = DateTime.utc(2026, 12, 28, 12);
    forms = [];
    reply = (form) => granted('acceso-1', refresh: 'renovar-1');
  });

  tearDown(() => home.deleteSync(recursive: true));

  test('el desafío PKCE coincide con el ejemplo del RFC 7636', () {
    expect(
      SpotifyAuth.challengeFor('dBjftJeZ4CVP-mB92K27uhbUJU1p1r_wW1gFWFOEjXk'),
      'E9Melhoa2OwvFrEMTJguCHaoeK1t8URWbuGJSstw-cM',
    );
    expect(SpotifyAuth.createVerifier(), hasLength(64));
  });

  test('el enlace de inicio pide los permisos y usa PKCE', () {
    final url = auth().startLogin();

    expect(url.host, 'accounts.spotify.com');
    expect(url.queryParameters['client_id'], 'cliente');
    expect(url.queryParameters['code_challenge_method'], 'S256');
    expect(
      url.queryParameters['redirect_uri'],
      'http://127.0.0.1:8888/callback',
    );
    expect(
      url.queryParameters['scope'],
      contains('user-modify-playback-state'),
    );
    expect(url.queryParameters['state'], isNotEmpty);
  });

  test('cambia el código por tokens y los guarda', () async {
    final spotify = auth();
    final url = spotify.startLogin();

    await spotify.finishLogin(
      code: 'codigo',
      state: url.queryParameters['state']!,
    );

    expect(forms.single['grant_type'], 'authorization_code');
    expect(forms.single['code'], 'codigo');
    expect(forms.single['code_verifier'], hasLength(64));
    expect(
      SpotifyAuth.challengeFor(forms.single['code_verifier']!),
      url.queryParameters['code_challenge'],
    );
    expect(spotify.linked, isTrue);
    expect(await spotify.accessToken(), 'acceso-1');
    expect(jsonDecode(tokens.readAsStringSync())['refreshToken'], 'renovar-1');
  });

  test('rechaza un estado distinto o un inicio vencido', () async {
    final spotify = auth();
    spotify.startLogin();

    await expectLater(
      spotify.finishLogin(code: 'codigo', state: 'otro'),
      throwsA(isA<SpotifyAuthException>()),
    );

    final url = spotify.startLogin();
    now = now.add(const Duration(minutes: 11));
    await expectLater(
      spotify.finishLogin(code: 'c', state: url.queryParameters['state']!),
      throwsA(isA<SpotifyAuthException>()),
    );
    expect(forms, isEmpty);
  });

  test('renueva el token vencido y guarda el nuevo de renovación', () async {
    final spotify = auth();
    final url = spotify.startLogin();
    await spotify.finishLogin(
      code: 'codigo',
      state: url.queryParameters['state']!,
    );

    now = now.add(const Duration(hours: 2));
    reply = (form) => granted('acceso-2', refresh: 'renovar-2');

    expect(await spotify.accessToken(), 'acceso-2');
    expect(forms.last['grant_type'], 'refresh_token');
    expect(forms.last['refresh_token'], 'renovar-1');

    final reloaded = auth();
    expect(await reloaded.accessToken(), 'acceso-2');
  });

  test('sin vincular o con la renovación revocada pide vincular', () async {
    await expectLater(auth().accessToken(), throwsA(isA<SpotifyNotLinked>()));

    final spotify = auth();
    final url = spotify.startLogin();
    await spotify.finishLogin(
      code: 'codigo',
      state: url.queryParameters['state']!,
    );
    now = now.add(const Duration(hours: 2));
    reply = (form) =>
        http.Response(jsonEncode({'error': 'invalid_grant'}), 400);

    await expectLater(spotify.accessToken(), throwsA(isA<SpotifyNotLinked>()));
    expect(spotify.linked, isFalse);
    expect(tokens.existsSync(), isFalse);
  });
}

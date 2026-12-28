import 'dart:convert';

import 'package:http/http.dart' as http;

import '../tools/server_tools.dart';
import 'spotify_auth.dart';

class SpotifyException extends ServerToolException {
  const SpotifyException(this.code, super.message);

  final String code;
}

class SpotifyClient {
  SpotifyClient(this._auth, {http.Client? client})
    : _client = client ?? http.Client();

  static const _host = 'api.spotify.com';

  final SpotifyAuth _auth;
  final http.Client _client;

  Future<Map<String, Object?>> get(
    String path, [
    Map<String, String>? query,
  ]) async => await _send('GET', path, query: query) ?? const {};

  Future<Map<String, Object?>?> put(
    String path, {
    Map<String, String>? query,
    Map<String, Object?>? body,
  }) => _send('PUT', path, query: query, body: body);

  Future<Map<String, Object?>?> post(
    String path, {
    Map<String, String>? query,
  }) => _send('POST', path, query: query);

  void close() => _client.close();

  Future<Map<String, Object?>?> _send(
    String method,
    String path, {
    Map<String, String>? query,
    Map<String, Object?>? body,
  }) async {
    var response = await _request(method, path, query, body, false);
    if (response.statusCode == 401) {
      response = await _request(method, path, query, body, true);
    }
    final status = response.statusCode;
    if (status == 204 || response.body.isEmpty) {
      if (status >= 400) {
        throw _failure(status, path, const {});
      }
      return null;
    }
    final decoded = _decode(response.body);
    if (status >= 400) {
      throw _failure(status, path, decoded);
    }
    return decoded;
  }

  Future<http.Response> _request(
    String method,
    String path,
    Map<String, String>? query,
    Map<String, Object?>? body,
    bool forceRefresh,
  ) async {
    final token = await _auth.accessToken(forceRefresh: forceRefresh);
    final request = http.Request(
      method,
      Uri.https(_host, '/v1$path', query?.isEmpty ?? true ? null : query),
    )..headers['authorization'] = 'Bearer $token';
    if (body != null) {
      request.headers['content-type'] = 'application/json';
      request.body = jsonEncode(body);
    } else if (method != 'GET') {
      request.headers['content-length'] = '0';
    }
    return http.Response.fromStream(await _client.send(request));
  }

  static SpotifyException _failure(
    int status,
    String path,
    Map<String, Object?> body,
  ) {
    final error = body['error'];
    final reason = error is Map<String, Object?> ? error['reason'] : null;
    final message = error is Map<String, Object?> ? error['message'] : null;
    if (reason == 'NO_ACTIVE_DEVICE' ||
        (status == 404 && path.startsWith('/me/player'))) {
      return const SpotifyException(
        'no_device',
        'Spotify no tiene un dispositivo activo. Vuelve a intentarlo con '
            'spotify_play, que abre Spotify en el teléfono; no uses '
            'media_play_search.',
      );
    }
    if (reason == 'PREMIUM_REQUIRED') {
      return const SpotifyException(
        'premium',
        'Controlar la reproducción requiere Spotify Premium.',
      );
    }
    if (status == 429) {
      return const SpotifyException(
        'rate_limited',
        'Spotify pidió esperar un momento antes de más peticiones.',
      );
    }
    if (status == 403) {
      return SpotifyException(
        'forbidden',
        'Spotify no permitió la acción${message is String ? ': $message' : ''}.',
      );
    }
    return SpotifyException(
      'error',
      'Spotify respondió con un error $status'
          '${message is String ? ': $message' : ''}.',
    );
  }

  static Map<String, Object?> _decode(String body) {
    try {
      final decoded = jsonDecode(body);
      return decoded is Map<String, Object?> ? decoded : const {};
    } on FormatException {
      return const {};
    }
  }
}

import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:http/http.dart' as http;

import '../tools/server_tools.dart';

class SpotifyNotLinked extends ServerToolException {
  const SpotifyNotLinked()
    : super(
        'Spotify no está vinculado. El usuario debe ejecutar '
        'admin.dart spotify-login una vez.',
      );
}

class SpotifyAuthException implements Exception {
  const SpotifyAuthException(this.code);

  final String code;

  @override
  String toString() => 'SpotifyAuthException($code)';
}

class SpotifyTokens {
  const SpotifyTokens({
    required this.accessToken,
    required this.refreshToken,
    required this.expiresAt,
    required this.scope,
  });

  factory SpotifyTokens.fromJson(Map<String, Object?> json) => SpotifyTokens(
    accessToken: json['accessToken']! as String,
    refreshToken: json['refreshToken']! as String,
    expiresAt: DateTime.parse(json['expiresAt']! as String),
    scope: json['scope'] as String? ?? '',
  );

  final String accessToken;
  final String refreshToken;
  final DateTime expiresAt;
  final String scope;

  Map<String, Object?> toJson() => {
    'accessToken': accessToken,
    'refreshToken': refreshToken,
    'expiresAt': expiresAt.toUtc().toIso8601String(),
    'scope': scope,
  };
}

class _PendingLogin {
  const _PendingLogin(this.state, this.verifier, this.createdAt);

  final String state;
  final String verifier;
  final DateTime createdAt;
}

class SpotifyAuth {
  SpotifyAuth({
    required this.clientId,
    required this.redirectUri,
    required this.tokenFile,
    http.Client? client,
    DateTime Function()? clock,
    this.loginTtl = const Duration(minutes: 10),
  }) : _client = client ?? http.Client(),
       _clock = clock ?? DateTime.now;

  static const scopes = [
    'user-read-playback-state',
    'user-modify-playback-state',
    'user-read-currently-playing',
    'playlist-read-private',
    'playlist-read-collaborative',
    'user-library-read',
    'user-library-modify',
  ];
  static final _tokenUri = Uri.parse('https://accounts.spotify.com/api/token');
  static final _random = Random.secure();

  final String clientId;
  final String redirectUri;
  final File tokenFile;
  final Duration loginTtl;
  final http.Client _client;
  final DateTime Function() _clock;
  _PendingLogin? _pending;
  SpotifyTokens? _tokens;
  Future<SpotifyTokens>? _refreshing;

  bool get linked => _load() != null;

  static String createVerifier() {
    const alphabet =
        'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~';
    return List.generate(
      64,
      (_) => alphabet[_random.nextInt(alphabet.length)],
    ).join();
  }

  static String challengeFor(String verifier) => base64Url
      .encode(sha256.convert(ascii.encode(verifier)).bytes)
      .replaceAll('=', '');

  Uri startLogin() {
    final verifier = createVerifier();
    final state = createVerifier().substring(0, 24);
    _pending = _PendingLogin(state, verifier, _clock());
    return Uri.https('accounts.spotify.com', '/authorize', {
      'client_id': clientId,
      'response_type': 'code',
      'redirect_uri': redirectUri,
      'code_challenge_method': 'S256',
      'code_challenge': challengeFor(verifier),
      'state': state,
      'scope': scopes.join(' '),
    });
  }

  Future<void> finishLogin({
    required String code,
    required String state,
  }) async {
    final pending = _pending;
    if (pending == null || pending.state != state) {
      throw const SpotifyAuthException('invalid_state');
    }
    if (_clock().difference(pending.createdAt) > loginTtl) {
      _pending = null;
      throw const SpotifyAuthException('login_expired');
    }
    _pending = null;
    final tokens = await _requestTokens({
      'grant_type': 'authorization_code',
      'code': code,
      'redirect_uri': redirectUri,
      'client_id': clientId,
      'code_verifier': pending.verifier,
    }, previousRefresh: null);
    _save(tokens);
  }

  Future<String> accessToken({bool forceRefresh = false}) async {
    final tokens = _load();
    if (tokens == null) {
      throw const SpotifyNotLinked();
    }
    final fresh = _clock().isBefore(
      tokens.expiresAt.subtract(const Duration(minutes: 1)),
    );
    if (fresh && !forceRefresh) {
      return tokens.accessToken;
    }
    final refreshing = _refreshing ??= _refresh(tokens).whenComplete(() {
      _refreshing = null;
    });
    return (await refreshing).accessToken;
  }

  void unlink() {
    _tokens = null;
    _pending = null;
    if (tokenFile.existsSync()) {
      tokenFile.deleteSync();
    }
  }

  void close() => _client.close();

  Future<SpotifyTokens> _refresh(SpotifyTokens tokens) async {
    final renewed = await _requestTokens({
      'grant_type': 'refresh_token',
      'refresh_token': tokens.refreshToken,
      'client_id': clientId,
    }, previousRefresh: tokens.refreshToken);
    _save(renewed);
    return renewed;
  }

  Future<SpotifyTokens> _requestTokens(
    Map<String, String> form, {
    required String? previousRefresh,
  }) async {
    final response = await _client.post(
      _tokenUri,
      headers: {'content-type': 'application/x-www-form-urlencoded'},
      body: form,
    );
    final body = _decode(response.body);
    if (response.statusCode != 200) {
      final code = body['error'];
      if (code == 'invalid_grant' && previousRefresh != null) {
        unlink();
        throw const SpotifyNotLinked();
      }
      throw SpotifyAuthException(code is String ? code : 'token_error');
    }
    final access = body['access_token'];
    final expiresIn = body['expires_in'];
    final refresh = body['refresh_token'] ?? previousRefresh;
    if (access is! String || expiresIn is! int || refresh is! String) {
      throw const SpotifyAuthException('invalid_token_response');
    }
    return SpotifyTokens(
      accessToken: access,
      refreshToken: refresh,
      expiresAt: _clock().add(Duration(seconds: expiresIn)),
      scope: body['scope'] as String? ?? '',
    );
  }

  SpotifyTokens? _load() {
    final cached = _tokens;
    if (cached != null) {
      return cached;
    }
    if (!tokenFile.existsSync()) {
      return null;
    }
    try {
      final json = jsonDecode(tokenFile.readAsStringSync());
      return _tokens = SpotifyTokens.fromJson(json as Map<String, Object?>);
    } on Object {
      return null;
    }
  }

  void _save(SpotifyTokens tokens) {
    _tokens = tokens;
    tokenFile.parent.createSync(recursive: true);
    final temporary = File('${tokenFile.path}.tmp');
    temporary.writeAsStringSync(jsonEncode(tokens.toJson()), flush: true);
    temporary.renameSync(tokenFile.path);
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

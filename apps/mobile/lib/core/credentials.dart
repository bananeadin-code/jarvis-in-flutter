import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

class Credentials {
  const Credentials({
    required this.brainUrl,
    required this.token,
    required this.deviceName,
  });

  final Uri brainUrl;
  final String token;
  final String deviceName;

  Uri get socketUrl => brainUrl.replace(
    scheme: brainUrl.scheme == 'https' ? 'wss' : 'ws',
    path: '/ws',
  );

  Map<String, String> get authHeaders => {'authorization': 'Bearer $token'};
}

Uri normalizeBrainUrl(String input) {
  var text = input.trim();
  if (text.isEmpty) {
    throw const FormatException('Escribe la dirección del Brain');
  }
  if (!text.contains('://')) {
    text = 'https://$text';
  }
  final uri = Uri.tryParse(text);
  if (uri == null || uri.host.isEmpty) {
    throw const FormatException('La dirección del Brain no es válida');
  }
  if (uri.scheme != 'https') {
    throw const FormatException('La dirección debe usar https://');
  }
  return Uri(
    scheme: uri.scheme,
    host: uri.host,
    port: uri.hasPort ? uri.port : null,
  );
}

abstract interface class CredentialsStore {
  Future<Credentials?> load();

  Future<void> save(Credentials credentials);

  Future<void> clear();
}

class SecureCredentialsStore implements CredentialsStore {
  const SecureCredentialsStore([this._storage = const FlutterSecureStorage()]);

  static const _urlKey = 'brain_url';
  static const _tokenKey = 'device_token';
  static const _nameKey = 'device_name';

  final FlutterSecureStorage _storage;

  @override
  Future<Credentials?> load() async {
    final url = await _storage.read(key: _urlKey);
    final token = await _storage.read(key: _tokenKey);
    final name = await _storage.read(key: _nameKey);
    if (url == null || token == null || name == null) {
      return null;
    }
    return Credentials(
      brainUrl: Uri.parse(url),
      token: token,
      deviceName: name,
    );
  }

  @override
  Future<void> save(Credentials credentials) async {
    await _storage.write(key: _urlKey, value: credentials.brainUrl.toString());
    await _storage.write(key: _tokenKey, value: credentials.token);
    await _storage.write(key: _nameKey, value: credentials.deviceName);
  }

  @override
  Future<void> clear() async {
    await _storage.delete(key: _urlKey);
    await _storage.delete(key: _tokenKey);
    await _storage.delete(key: _nameKey);
  }
}

final credentialsStoreProvider = Provider<CredentialsStore>(
  (ref) => const SecureCredentialsStore(),
);

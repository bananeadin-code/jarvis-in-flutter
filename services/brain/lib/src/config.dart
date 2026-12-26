import 'dart:io';

class Config {
  const Config({required this.port, required this.environment});

  final int port;
  final String environment;

  bool get isProduction => environment == 'production';

  factory Config.fromEnvironment([Map<String, String>? env]) {
    final values = env ?? Platform.environment;
    final rawPort = values['PORT'] ?? '8080';
    final port = int.tryParse(rawPort);
    if (port == null || port <= 0 || port > 65535) {
      throw FormatException('PORT inválido: $rawPort');
    }
    return Config(
      port: port,
      environment: values['JARVIS_ENV'] ?? 'development',
    );
  }
}

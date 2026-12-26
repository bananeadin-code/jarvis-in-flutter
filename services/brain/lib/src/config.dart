import 'dart:io';

class Config {
  const Config({
    required this.port,
    required this.environment,
    this.anthropicApiKey,
    this.model = defaultModel,
    this.effort = defaultEffort,
  });

  static const defaultModel = 'claude-opus-5-5';
  static const defaultEffort = 'low';
  static const _efforts = {'low', 'medium', 'high', 'xhigh', 'max'};

  final int port;
  final String environment;
  final String? anthropicApiKey;
  final String model;
  final String effort;

  bool get isProduction => environment == 'production';

  String requireApiKey() {
    final key = anthropicApiKey;
    if (key == null || key.isEmpty) {
      throw StateError('Falta la variable ANTHROPIC_API_KEY');
    }
    return key;
  }

  factory Config.fromEnvironment([Map<String, String>? env]) {
    final values = env ?? Platform.environment;
    final rawPort = values['PORT'] ?? '8080';
    final port = int.tryParse(rawPort);
    if (port == null || port <= 0 || port > 65535) {
      throw FormatException('PORT inválido: $rawPort');
    }
    final effort = values['JARVIS_EFFORT'] ?? defaultEffort;
    if (!_efforts.contains(effort)) {
      throw FormatException('JARVIS_EFFORT inválido: $effort');
    }
    return Config(
      port: port,
      environment: values['JARVIS_ENV'] ?? 'development',
      anthropicApiKey: values['ANTHROPIC_API_KEY'],
      model: values['JARVIS_MODEL'] ?? defaultModel,
      effort: effort,
    );
  }
}

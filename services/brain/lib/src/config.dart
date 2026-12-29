import 'dart:io';

class Config {
  const Config({
    required this.port,
    required this.environment,
    this.anthropicApiKey,
    this.model = defaultModel,
    this.effort = defaultEffort,
    this.provider = 'api',
    this.claudeCodeOauthToken,
    this.subscriptionModel,
    this.claudeExecutable = 'claude',
    this.jarvisHome = '.jarvis',
    this.maxSubscriptionUtilization = 0.8,
    this.adminToken,
    this.brainUrl = 'http://localhost:8080',
    this.spotifyClientId,
    this.spotifyRedirectUri = defaultSpotifyRedirectUri,
  });

  static const defaultSpotifyRedirectUri = 'http://127.0.0.1:8888/callback';

  static const defaultModel = 'claude-opus-5-5';
  static const defaultEffort = 'low';
  static const _efforts = {'low', 'medium', 'high', 'xhigh', 'max'};
  static const _providers = {'api', 'subscription'};

  final int port;
  final String environment;
  final String? anthropicApiKey;
  final String model;
  final String effort;
  final String provider;
  final String? claudeCodeOauthToken;
  final String? subscriptionModel;
  final String claudeExecutable;
  final String jarvisHome;
  final double maxSubscriptionUtilization;
  final String? adminToken;
  final String brainUrl;
  final String? spotifyClientId;
  final String spotifyRedirectUri;

  bool get hasSpotify => spotifyClientId?.isNotEmpty ?? false;

  bool get isProduction => environment == 'production';

  String get devicesFile => '$jarvisHome/devices.json';
  String get profileFile => '$jarvisHome/profile.md';
  String get spotifyTokenFile => '$jarvisHome/spotify.json';
  String get routinesFile => '$jarvisHome/routines.json';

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
    final provider = values['JARVIS_PROVIDER'] ?? 'api';
    if (!_providers.contains(provider)) {
      throw FormatException('JARVIS_PROVIDER inválido: $provider');
    }
    final rawUtilization =
        values['JARVIS_SUBSCRIPTION_MAX_UTILIZATION'] ?? '0.8';
    final utilization = double.tryParse(rawUtilization);
    if (utilization == null || utilization <= 0 || utilization > 1) {
      throw FormatException(
        'JARVIS_SUBSCRIPTION_MAX_UTILIZATION inválido: $rawUtilization',
      );
    }
    final home = values['HOME'];
    return Config(
      port: port,
      environment: values['JARVIS_ENV'] ?? 'development',
      anthropicApiKey: values['ANTHROPIC_API_KEY'],
      model: values['JARVIS_MODEL'] ?? defaultModel,
      effort: effort,
      provider: provider,
      claudeCodeOauthToken: values['CLAUDE_CODE_OAUTH_TOKEN'],
      subscriptionModel: values['JARVIS_SUBSCRIPTION_MODEL'],
      claudeExecutable: values['JARVIS_CLAUDE_BIN'] ?? 'claude',
      jarvisHome:
          values['JARVIS_HOME'] ?? (home == null ? '.jarvis' : '$home/.jarvis'),
      maxSubscriptionUtilization: utilization,
      adminToken: values['JARVIS_ADMIN_TOKEN'],
      brainUrl: values['JARVIS_BRAIN_URL'] ?? 'http://localhost:$port',
      spotifyClientId: values['SPOTIFY_CLIENT_ID'],
      spotifyRedirectUri:
          values['SPOTIFY_REDIRECT_URI'] ?? defaultSpotifyRedirectUri,
    );
  }
}

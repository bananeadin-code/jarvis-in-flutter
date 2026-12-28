import 'package:jarvis_brain/jarvis_brain.dart';
import 'package:test/test.dart';

void main() {
  test('usa valores por defecto', () {
    final config = Config.fromEnvironment({});
    expect(config.port, 8080);
    expect(config.environment, 'development');
    expect(config.isProduction, isFalse);
  });

  test('lee PORT y JARVIS_ENV', () {
    final config = Config.fromEnvironment({
      'PORT': '9000',
      'JARVIS_ENV': 'production',
    });
    expect(config.port, 9000);
    expect(config.isProduction, isTrue);
  });

  test('rechaza un PORT inválido', () {
    expect(
      () => Config.fromEnvironment({'PORT': 'abc'}),
      throwsFormatException,
    );
    expect(
      () => Config.fromEnvironment({'PORT': '70000'}),
      throwsFormatException,
    );
  });

  test('configura el modelo con valores por defecto', () {
    final config = Config.fromEnvironment({});
    expect(config.model, Config.defaultModel);
    expect(config.effort, 'low');
    expect(config.requireApiKey, throwsStateError);
  });

  test('lee la API key, el modelo y el esfuerzo', () {
    final config = Config.fromEnvironment({
      'ANTHROPIC_API_KEY': 'clave',
      'JARVIS_MODEL': 'claude-haiku-5-5',
      'JARVIS_EFFORT': 'medium',
    });
    expect(config.requireApiKey(), 'clave');
    expect(config.model, 'claude-haiku-5-5');
    expect(config.effort, 'medium');
  });

  test('rechaza un esfuerzo inválido', () {
    expect(
      () => Config.fromEnvironment({'JARVIS_EFFORT': 'turbo'}),
      throwsFormatException,
    );
  });

  test('usa la API como proveedor por defecto', () {
    final config = Config.fromEnvironment({'HOME': '/home/jarvis'});
    expect(config.provider, 'api');
    expect(config.jarvisHome, '/home/jarvis/.jarvis');
    expect(config.maxSubscriptionUtilization, 0.8);
  });

  test('lee la configuración de la suscripción', () {
    final config = Config.fromEnvironment({
      'JARVIS_PROVIDER': 'subscription',
      'CLAUDE_CODE_OAUTH_TOKEN': 'token',
      'JARVIS_SUBSCRIPTION_MODEL': 'claude-sonnet-5-5',
      'JARVIS_SUBSCRIPTION_MAX_UTILIZATION': '0.6',
    });
    expect(config.provider, 'subscription');
    expect(config.claudeCodeOauthToken, 'token');
    expect(config.subscriptionModel, 'claude-sonnet-5-5');
    expect(config.maxSubscriptionUtilization, 0.6);
  });

  test('rechaza un proveedor o un límite inválidos', () {
    expect(
      () => Config.fromEnvironment({'JARVIS_PROVIDER': 'gratis'}),
      throwsFormatException,
    );
    expect(
      () => Config.fromEnvironment({
        'JARVIS_SUBSCRIPTION_MAX_UTILIZATION': '1.5',
      }),
      throwsFormatException,
    );
  });

  test('Spotify se activa con su client id y usa la redirección local', () {
    expect(Config.fromEnvironment({}).hasSpotify, isFalse);

    final config = Config.fromEnvironment({
      'SPOTIFY_CLIENT_ID': 'cliente',
      'JARVIS_HOME': '/data',
    });

    expect(config.hasSpotify, isTrue);
    expect(config.spotifyRedirectUri, 'http://127.0.0.1:8888/callback');
    expect(config.spotifyTokenFile, '/data/spotify.json');
  });
}

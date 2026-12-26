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
}

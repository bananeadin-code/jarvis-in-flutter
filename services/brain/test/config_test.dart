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
}

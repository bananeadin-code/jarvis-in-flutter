import 'package:flutter_test/flutter_test.dart';
import 'package:jarvis_in_flutter/features/confirmation/confirmation.dart';

void main() {
  test('entiende un sí o un no aunque venga del dictado', () {
    expect(parseAnswer('Sí.'), isTrue);
    expect(parseAnswer('sí, envíalo'), isTrue);
    expect(parseAnswer('  Adelante '), isTrue);
    expect(parseAnswer('No'), isFalse);
    expect(parseAnswer('mejor no'), isFalse);
  });

  test('cualquier otra cosa no cuenta como sí', () {
    expect(parseAnswer('sí pero cambia el texto'), isNull);
    expect(parseAnswer('¿qué hora es?'), isNull);
    expect(parseAnswer(''), isNull);
  });
}

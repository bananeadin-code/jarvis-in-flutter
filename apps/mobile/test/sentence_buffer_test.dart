import 'package:flutter_test/flutter_test.dart';
import 'package:jarvis_in_flutter/features/voice/sentence_buffer.dart';

void main() {
  test('entrega frases completas a medida que llega el texto', () {
    final buffer = SentenceBuffer();

    expect(buffer.add('Buenas tar'), isEmpty);
    expect(buffer.add('des, señor. Hoy hace'), ['Buenas tardes, señor.']);
    expect(buffer.add(' sol! ¿Algo más? '), ['Hoy hace sol!', '¿Algo más?']);
    expect(buffer.flush(), isEmpty);
  });

  test('no corta números ni termina frases sin espacio después', () {
    final buffer = SentenceBuffer();

    expect(buffer.add('La temperatura es de 21.5 grados'), isEmpty);
    expect(buffer.flush(), ['La temperatura es de 21.5 grados']);
  });

  test('reiniciar descarta lo pendiente', () {
    final buffer = SentenceBuffer()..add('texto a medias');

    buffer.reset();

    expect(buffer.flush(), isEmpty);
  });
}

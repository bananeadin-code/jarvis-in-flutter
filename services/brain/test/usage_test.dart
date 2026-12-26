import 'package:jarvis_brain/jarvis_brain.dart';
import 'package:test/test.dart';

void main() {
  test('estima el costo con caché incluida', () {
    final cost = estimateCostUsd(
      'claude-opus-5-5',
      const ModelUsage(
        inputTokens: 1000000,
        outputTokens: 100000,
        cacheReadInputTokens: 1000000,
      ),
    );
    expect(cost, closeTo(4 + 2 + 0.2, 1e-9));
  });

  test('devuelve null para un modelo sin precio conocido', () {
    expect(estimateCostUsd('modelo-desconocido', const ModelUsage()), isNull);
  });
}

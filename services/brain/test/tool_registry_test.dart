import 'package:jarvis_brain/jarvis_brain.dart';
import 'package:test/test.dart';

void main() {
  test('el catálogo del teléfono incluye música y notificaciones', () {
    final names = deviceTools.apiTools.map((tool) => tool['name']);

    expect(names, [
      'device_time',
      'media_control',
      'media_volume',
      'media_now_playing',
      'notifications_read',
      'notifications_reply',
    ]);
    expect(deviceTools.mcpTools, hasLength(6));
  });

  test('cada herramienta declara un esquema cerrado', () {
    for (final tool in deviceTools.all) {
      expect(tool.inputSchema['type'], 'object', reason: tool.name);
      expect(tool.inputSchema['additionalProperties'], isFalse);
    }
  });

  test('responder pide confirmación y se resume desde sus datos', () {
    final reply = deviceTools['notifications_reply']!;

    expect(reply.risk, RiskLevel.confirm);
    expect(
      reply.summary({'id': 'n1', 'texto': 'llego en 10'}),
      'Responder con el mensaje «llego en 10»',
    );
  });
}

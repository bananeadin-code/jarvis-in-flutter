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
    ]);
    expect(deviceTools.mcpTools, hasLength(5));
  });

  test('cada herramienta declara un esquema cerrado', () {
    for (final tool in deviceTools.all) {
      expect(tool.inputSchema['type'], 'object', reason: tool.name);
      expect(tool.inputSchema['additionalProperties'], isFalse);
    }
  });
}

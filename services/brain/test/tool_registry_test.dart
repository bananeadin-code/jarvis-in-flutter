import 'package:jarvis_brain/jarvis_brain.dart';
import 'package:test/test.dart';

void main() {
  test(
    'el catálogo del teléfono incluye música, notificaciones y conectividad',
    () {
      final names = deviceTools.apiTools.map((tool) => tool['name']);

      expect(names, [
        'device_time',
        'media_control',
        'media_volume',
        'media_now_playing',
        'notifications_read',
        'notifications_reply',
        'connectivity_set',
      ]);
      expect(deviceTools.mcpTools, hasLength(7));
    },
  );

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

  test('apagar wifi o datos pide confirmación; lo demás es libre', () {
    final tool = deviceTools['connectivity_set']!;
    const engine = PolicyEngine();
    final trust = TrustContext(now: DateTime(2026, 12, 28));

    PolicyDecision decide(String red, bool encender) =>
        engine.decide(tool, trust, {'red': red, 'encender': encender});

    expect(decide('wifi', true), isA<Allow>());
    expect(decide('bluetooth', false), isA<Allow>());
    expect(decide('wifi', false), isA<NeedsApproval>());
    expect(decide('datos', false), isA<NeedsApproval>());
    expect(
      tool.summary({'red': 'datos', 'encender': false}),
      'Apagar los datos móviles',
    );
  });
}

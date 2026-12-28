import 'package:jarvis_brain/jarvis_brain.dart';
import 'package:test/test.dart';

void main() {
  test(
    'el catálogo del teléfono incluye música, notificaciones, sistema y apps',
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
        'device_status',
        'flashlight_set',
        'dnd_set',
        'ringer_set',
        'alarm_set',
        'timer_set',
        'app_open',
        'media_play_search',
        'maps_navigate',
        'brightness_set',
        'screen_lock',
      ]);
      expect(deviceTools.mcpTools, hasLength(18));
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

  test('los controles del teléfono de la 3B no piden confirmación', () {
    const engine = PolicyEngine();
    final trust = TrustContext(now: DateTime(2026, 12, 28));
    const inputs = <String, Map<String, Object?>>{
      'device_status': {},
      'flashlight_set': {'encender': true},
      'dnd_set': {'modo': 'silencio_total'},
      'ringer_set': {'modo': 'silencio'},
      'alarm_set': {'hora': 7, 'minuto': 0},
      'timer_set': {'segundos': 60},
      'app_open': {'nombre': 'WhatsApp'},
      'media_play_search': {'busqueda': 'Queen'},
      'maps_navigate': {'destino': 'casa'},
      'brightness_set': {'porcentaje': 40},
      'screen_lock': {},
    };

    for (final entry in inputs.entries) {
      expect(
        engine.decide(deviceTools[entry.key], trust, entry.value),
        isA<Allow>(),
        reason: entry.key,
      );
    }
  });

  test('los modos y días se ofrecen como listas cerradas', () {
    List<Object?> enumOf(String tool, String field) {
      final properties =
          deviceTools[tool]!.inputSchema['properties']! as Map<String, Object?>;
      final schema = properties[field]! as Map<String, Object?>;
      final items = schema['items'] as Map<String, Object?>?;
      return ((items ?? schema)['enum'])! as List<Object?>;
    }

    expect(enumOf('ringer_set', 'modo'), ['normal', 'vibrar', 'silencio']);
    expect(enumOf('dnd_set', 'modo'), contains('silencio_total'));
    expect(enumOf('alarm_set', 'dias'), hasLength(7));
    expect(enumOf('media_play_search', 'app'), contains('spotify'));
    expect(enumOf('media_play_search', 'tipo'), [
      'cualquiera',
      'playlist',
      'artista',
      'album',
      'cancion',
    ]);
    expect(enumOf('maps_navigate', 'modo'), ['auto', 'caminando', 'bicicleta']);
  });
}

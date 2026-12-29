import 'package:jarvis_brain/jarvis_brain.dart';
import 'package:test/test.dart';

void main() {
  test(
    'el catálogo incluye música, notificaciones, sistema, apps y mensajería',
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
        'contacts_find',
        'whatsapp_send',
        'sms_send',
        'call_start',
        'call_answer',
        'call_end',
        'location_get',
        'system_toggle',
        'volume_set',
        'bluetooth_devices',
        'bluetooth_connect',
        'driving_mode',
        'reminder_set',
        'reminder_list',
        'reminder_cancel',
        'calendar_events',
        'calendar_add',
        'wake_word',
      ]);
      expect(deviceTools.mcpTools, hasLength(36));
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

  test('mandar mensajes y llamar piden confirmación; lo demás es libre', () {
    const engine = PolicyEngine();
    final trust = TrustContext(now: DateTime(2026, 12, 28));

    for (final name in ['whatsapp_send', 'sms_send', 'call_start']) {
      expect(
        engine.decide(deviceTools[name], trust, {
          'contacto': 'Ana',
          'texto': 'Hola',
        }),
        isA<NeedsApproval>(),
        reason: name,
      );
    }
    for (final name in [
      'contacts_find',
      'call_answer',
      'call_end',
      'location_get',
    ]) {
      expect(
        engine.decide(deviceTools[name], trust, const {}),
        isA<Allow>(),
        reason: name,
      );
    }
  });

  test('los envíos se resumen con el contacto y el texto', () {
    const input = {'contacto': 'Ana', 'texto': 'Llego en 10'};

    expect(
      deviceTools['whatsapp_send']!.summary(input),
      'Enviar por WhatsApp a Ana: «Llego en 10»',
    );
    expect(
      deviceTools['sms_send']!.summary(input),
      'Enviar un SMS a Ana: «Llego en 10»',
    );
    expect(deviceTools['call_start']!.summary(input), 'Llamar a Ana');
  });

  test('solo activar el modo avión pide confirmación', () {
    final tool = deviceTools['system_toggle']!;
    const engine = PolicyEngine();
    final trust = TrustContext(now: DateTime(2026, 12, 29));

    PolicyDecision decide(String opcion, bool encender) =>
        engine.decide(tool, trust, {'opcion': opcion, 'encender': encender});

    expect(decide('modo_avion', true), isA<NeedsApproval>());
    expect(decide('modo_avion', false), isA<Allow>());
    expect(decide('ubicacion', false), isA<Allow>());
    expect(decide('modo_oscuro', true), isA<Allow>());
    expect(
      tool.summary({'opcion': 'modo_avion', 'encender': true}),
      'Activar el modo avión',
    );
    for (final name in [
      'volume_set',
      'bluetooth_devices',
      'bluetooth_connect',
    ]) {
      expect(
        engine.decide(deviceTools[name], trust, const {}),
        isA<Allow>(),
        reason: name,
      );
    }
  });

  test('el modo manejo, los recordatorios y el calendario son libres', () {
    const engine = PolicyEngine();
    final trust = TrustContext(now: DateTime(2026, 12, 29));

    for (final name in [
      'driving_mode',
      'reminder_set',
      'reminder_list',
      'reminder_cancel',
      'calendar_events',
      'calendar_add',
      'wake_word',
    ]) {
      expect(
        engine.decide(deviceTools[name], trust, const {}),
        isA<Allow>(),
        reason: name,
      );
    }
  });
}

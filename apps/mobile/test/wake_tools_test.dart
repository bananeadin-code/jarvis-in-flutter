import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jarvis_in_flutter/features/assist/wake_api.g.dart';
import 'package:jarvis_in_flutter/features/assist/wake_tools.dart';

class FakeWakeApi extends Fake implements WakeHostApi {
  var enabled = false;
  var custom = false;
  var permission = true;
  var sensitivity = 'media';
  String? error;

  @override
  Future<WakeState> setSensitivity(String level) async {
    sensitivity = level;
    return state();
  }

  @override
  Future<WakeState> state() async => WakeState(
    enabled: enabled,
    running: enabled,
    customModel: custom,
    peakScore: 0.123,
    audioLevel: 42,
    chunks: 900,
    sensitivity: sensitivity,
    error: error,
  );

  @override
  Future<WakeState> setEnabled(bool value) async {
    if (value && !permission) {
      throw PlatformException(
        code: 'no_permission',
        message: 'Jarvis no tiene permiso de micrófono.',
      );
    }
    enabled = value;
    return state();
  }
}

void main() {
  late FakeWakeApi api;
  late WakeTools tools;

  setUp(() {
    api = FakeWakeApi();
    tools = WakeTools(api);
  });

  test('se activa, se consulta y se desactiva por voz', () async {
    expect(await tools.handle({'accion': 'activar'}), {
      'activa': true,
      'escuchando': true,
      'palabra': 'Hey Jarvis',
      'sensibilidad': 'media',
      'nivelAudio': 42,
      'puntuacionMaxima': 0.12,
      'fragmentosAnalizados': 900,
    });
    expect((await tools.handle({'accion': 'estado'}))['activa'], isTrue);
    expect((await tools.handle({'accion': 'desactivar'}))['activa'], isFalse);
  });

  test('con el modelo propio la palabra es solo Jarvis', () async {
    api.custom = true;

    expect((await tools.handle({'accion': 'estado'}))['palabra'], 'Jarvis');
  });

  test('el menú alterna entre encendida y apagada', () async {
    expect((await tools.toggle()).enabled, isTrue);
    expect((await tools.toggle()).enabled, isFalse);
  });

  test('sin permiso de micrófono lo explica', () async {
    api.permission = false;

    expect(
      (await tools.handle({'accion': 'activar'}))['mensaje'],
      contains('micrófono'),
    );
    await expectLater(
      tools.handle({'accion': 'cantar'}),
      throwsA(isA<FormatException>()),
    );
  });

  test('el estado incluye el último error del servicio', () async {
    api.error = 'Otra app está usando el micrófono.';

    final state = await tools.handle({'accion': 'estado'});

    expect(state['error'], 'Otra app está usando el micrófono.');
    expect(state, isNot(contains('nivelAudio')));
  });

  test('la sensibilidad se ajusta por voz y el menú la rota', () async {
    expect(
      (await tools.handle({
        'accion': 'sensibilidad',
        'nivel': 'alta',
      }))['sensibilidad'],
      'alta',
    );
    expect((await tools.nextSensitivity()).sensitivity, 'baja');
    expect((await tools.nextSensitivity()).sensitivity, 'media');
    await expectLater(
      tools.handle({'accion': 'sensibilidad', 'nivel': 'extrema'}),
      throwsA(isA<FormatException>()),
    );
  });
}

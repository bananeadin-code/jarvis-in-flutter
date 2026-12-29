import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jarvis_in_flutter/features/assist/wake_api.g.dart';
import 'package:jarvis_in_flutter/features/assist/wake_tools.dart';

class FakeWakeApi extends Fake implements WakeHostApi {
  var enabled = false;
  var custom = false;
  var permission = true;

  @override
  Future<WakeState> state() async =>
      WakeState(enabled: enabled, running: enabled, customModel: custom);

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
}

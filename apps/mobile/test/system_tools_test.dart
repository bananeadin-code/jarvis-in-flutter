import 'package:flutter_test/flutter_test.dart';
import 'package:jarvis_in_flutter/features/tools/system_api.g.dart';
import 'package:jarvis_in_flutter/features/tools/system_tools.dart';

class FakeSystemApi extends Fake implements SystemHostApi {
  var granted = true;
  final calls = <String>[];

  @override
  Future<ShizukuState> shizukuState() async =>
      ShizukuState(installed: true, running: granted, granted: granted);

  @override
  Future<int> setWifi(bool enabled) async {
    calls.add('wifi $enabled');
    return 0;
  }

  @override
  Future<int> setMobileData(bool enabled) async {
    calls.add('datos $enabled');
    return 0;
  }

  @override
  Future<int> setBluetooth(bool enabled) async {
    calls.add('bluetooth $enabled');
    return 1;
  }
}

void main() {
  late FakeSystemApi api;
  late SystemTools tools;

  setUp(() {
    api = FakeSystemApi();
    tools = SystemTools(api, disableDelay: const Duration(milliseconds: 10));
  });

  test('encender se aplica de inmediato y reporta el resultado', () async {
    expect(await tools.setConnectivity({'red': 'wifi', 'encender': true}), {
      'red': 'wifi',
      'encendido': true,
      'ok': true,
    });
    expect(
      (await tools.setConnectivity({
        'red': 'bluetooth',
        'encender': true,
      }))['ok'],
      isFalse,
    );
    expect(api.calls, ['wifi true', 'bluetooth true']);
  });

  test('apagar el wifi responde primero y apaga después', () async {
    final result = await tools.setConnectivity({
      'red': 'wifi',
      'encender': false,
    });

    expect(result['programado'], isTrue);
    expect(api.calls, isEmpty);

    await Future<void>.delayed(const Duration(milliseconds: 30));
    expect(api.calls, ['wifi false']);
  });

  test('apagar el Bluetooth no necesita esperar', () async {
    await tools.setConnectivity({'red': 'bluetooth', 'encender': false});

    expect(api.calls, ['bluetooth false']);
  });

  test('sin Shizuku explica cómo activarlo y no toca nada', () async {
    api.granted = false;

    final result = await tools.setConnectivity({
      'red': 'datos',
      'encender': true,
    });

    expect(result['shizuku'], isFalse);
    expect(result['mensaje'], contains('Activar Shizuku'));
    expect(api.calls, isEmpty);
  });

  test('rechaza redes o valores desconocidos', () async {
    await expectLater(
      tools.setConnectivity({'red': 'avion', 'encender': true}),
      throwsA(isA<FormatException>()),
    );
    await expectLater(
      tools.setConnectivity({'red': 'wifi', 'encender': 'si'}),
      throwsA(isA<FormatException>()),
    );
    expect(api.calls, isEmpty);
  });
}

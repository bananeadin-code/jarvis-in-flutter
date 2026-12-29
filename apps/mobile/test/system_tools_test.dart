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

  var connectCode = 0;
  var paired = [
    PairedDevice(name: 'Galaxy Buds2', address: 'AA', connected: false),
    PairedDevice(name: 'Mazda 3', address: 'BB', connected: true),
    PairedDevice(name: 'JBL Flip 5', address: 'CC', connected: false),
    PairedDevice(name: 'JBL Go', address: 'DD', connected: false),
  ];

  @override
  Future<int> setAirplaneMode(bool enabled) async {
    calls.add('avion $enabled');
    return 0;
  }

  @override
  Future<int> setLocation(bool enabled) async {
    calls.add('ubicacion $enabled');
    return 0;
  }

  @override
  Future<int> setBatterySaver(bool enabled) async {
    calls.add('ahorro $enabled');
    return 0;
  }

  @override
  Future<int> setDarkMode(bool enabled) async {
    calls.add('oscuro $enabled');
    return 0;
  }

  @override
  Future<List<PairedDevice>> bluetoothDevices() async => paired;

  @override
  Future<int> setBluetoothConnection(String address, bool connect) async {
    calls.add('conectar $address $connect');
    return connectCode;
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

  test('los interruptores del sistema se aplican al momento', () async {
    expect(await tools.toggle({'opcion': 'modo_oscuro', 'encender': true}), {
      'opcion': 'modo_oscuro',
      'encendido': true,
      'ok': true,
    });
    await tools.toggle({'opcion': 'ubicacion', 'encender': false});
    await tools.toggle({'opcion': 'ahorro_bateria', 'encender': true});

    expect(api.calls, ['oscuro true', 'ubicacion false', 'ahorro true']);
  });

  test('activar el modo avión responde primero y lo aplica después', () async {
    final result = await tools.toggle({
      'opcion': 'modo_avion',
      'encender': true,
    });

    expect(result['programado'], isTrue);
    expect(api.calls, isEmpty);
    await Future<void>.delayed(const Duration(milliseconds: 30));
    expect(api.calls, ['avion true']);

    await tools.toggle({'opcion': 'modo_avion', 'encender': false});
    expect(api.calls.last, 'avion false');
  });

  test('los interruptores necesitan Shizuku y una opción conocida', () async {
    await expectLater(
      tools.toggle({'opcion': 'linterna', 'encender': true}),
      throwsA(isA<FormatException>()),
    );
    api.granted = false;
    expect(
      (await tools.toggle({
        'opcion': 'modo_oscuro',
        'encender': true,
      }))['shizuku'],
      isFalse,
    );
    expect((await tools.bluetoothDevices({}))['shizuku'], isFalse);
    expect(api.calls, isEmpty);
  });

  test('lista los dispositivos Bluetooth emparejados', () async {
    expect(await tools.bluetoothDevices({}), {
      'dispositivos': [
        {'nombre': 'Galaxy Buds2', 'conectado': false},
        {'nombre': 'Mazda 3', 'conectado': true},
        {'nombre': 'JBL Flip 5', 'conectado': false},
        {'nombre': 'JBL Go', 'conectado': false},
      ],
    });
  });

  test('conecta y desconecta por nombre sin acentos ni mayúsculas', () async {
    expect(
      await tools.bluetoothConnect({
        'dispositivo': 'galaxy buds',
        'conectar': true,
      }),
      {'ok': true, 'dispositivo': 'Galaxy Buds2', 'conectado': true},
    );
    await tools.bluetoothConnect({'dispositivo': 'Mazda', 'conectar': false});

    expect(api.calls, ['conectar AA true', 'conectar BB false']);
  });

  test('si ya está como se pide no hace nada', () async {
    final result = await tools.bluetoothConnect({
      'dispositivo': 'mazda 3',
      'conectar': true,
    });

    expect(result['ok'], isTrue);
    expect(api.calls, isEmpty);
  });

  test('pregunta si hay varios y explica si no lo encuentra', () async {
    final both = await tools.bluetoothConnect({
      'dispositivo': 'jbl',
      'conectar': true,
    });
    expect(both['opciones'], ['JBL Flip 5', 'JBL Go']);

    final missing = await tools.bluetoothConnect({
      'dispositivo': 'Sony',
      'conectar': true,
    });
    expect(missing['ok'], isFalse);
    expect(missing['emparejados'], hasLength(4));
    expect(api.calls, isEmpty);
  });

  test('explica cuando Android no deja conectar', () async {
    api.connectCode = -4;

    final result = await tools.bluetoothConnect({
      'dispositivo': 'Galaxy Buds2',
      'conectar': true,
    });

    expect(result['ok'], isFalse);
    expect(result['mensaje'], contains('no deja'));
  });
}

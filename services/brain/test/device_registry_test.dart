import 'dart:io';

import 'package:jarvis_brain/jarvis_brain.dart';
import 'package:test/test.dart';

void main() {
  late Directory temp;
  late File file;
  late DateTime now;

  DeviceRegistry registry() => DeviceRegistry(file, clock: () => now);

  setUp(() async {
    temp = await Directory.systemTemp.createTemp('jarvis_devices_');
    file = File('${temp.path}/devices.json');
    now = DateTime.utc(2026, 12, 26, 12);
  });

  tearDown(() async {
    await temp.delete(recursive: true);
  });

  test('empareja con el código y autentica el token', () {
    final devices = registry();
    final code = devices.createPairingCode();

    final result = devices.pair(code.toLowerCase(), 'Galaxy A53');

    expect(result, isNotNull);
    expect(result!.token, startsWith(DeviceRegistry.tokenPrefix));
    expect(devices.authenticate(result.token)?.name, 'Galaxy A53');
    expect(devices.authenticate('jdv_inventado'), isNull);
  });

  test('guarda solo el hash del token y lo recupera al reiniciar', () {
    final devices = registry();
    final token = devices
        .pair(devices.createPairingCode(), 'Galaxy A53')!
        .token;

    expect(file.readAsStringSync(), isNot(contains(token)));
    expect(registry().authenticate(token)?.name, 'Galaxy A53');
  });

  test('el código es de un solo uso', () {
    final devices = registry();
    final code = devices.createPairingCode();

    expect(devices.pair(code, 'uno'), isNotNull);
    expect(devices.pair(code, 'dos'), isNull);
  });

  test('el código vence', () {
    final devices = registry();
    final code = devices.createPairingCode();

    now = now.add(const Duration(minutes: 6));

    expect(devices.pair(code, 'tarde'), isNull);
  });

  test('el código se invalida tras varios intentos fallidos', () {
    final devices = registry();
    final code = devices.createPairingCode();

    for (var i = 0; i < devices.maxAttempts; i++) {
      expect(devices.pair('ZZZZ-ZZZZ', 'atacante'), isNull);
    }

    expect(devices.pair(code, 'tarde'), isNull);
  });

  test('revocar un dispositivo invalida su token', () {
    final devices = registry();
    final result = devices.pair(devices.createPairingCode(), 'Galaxy A53')!;

    expect(devices.revoke(result.device.id), isTrue);
    expect(devices.authenticate(result.token), isNull);
    expect(registry().authenticate(result.token), isNull);
    expect(devices.revoke(result.device.id), isFalse);
  });
}

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'phone_tools.dart';
import 'system_api.g.dart';

class SystemTools {
  SystemTools(this._api, {this.disableDelay = const Duration(seconds: 2)});

  static const _networks = {'wifi', 'datos', 'bluetooth'};
  static const _toggles = {
    'modo_avion',
    'ubicacion',
    'ahorro_bateria',
    'modo_oscuro',
  };
  static const _bluetoothErrors = {
    -1: 'Este teléfono no tiene Bluetooth.',
    -2: 'El Bluetooth está apagado. Enciéndelo primero con connectivity_set.',
    -3: 'Ese dispositivo no está emparejado con el teléfono.',
    -4:
        'Esta versión de Android no deja que Jarvis conecte dispositivos '
        'Bluetooth.',
  };
  static const _maxOptions = 8;
  static const noShizuku = {
    'shizuku': false,
    'mensaje':
        'Shizuku no está activo. El usuario debe abrir la app Shizuku y '
        'pulsar Iniciar, y después permitir a Jarvis desde su menú, en '
        'Activar Shizuku.',
  };

  final SystemHostApi _api;
  final Duration disableDelay;

  Future<Map<String, Object?>> setConnectivity(
    Map<String, Object?> input,
  ) async {
    final network = input['red'];
    final enable = input['encender'];
    if (network is! String || !_networks.contains(network)) {
      throw FormatException('Red no válida: $network');
    }
    if (enable is! bool) {
      throw FormatException('Valor de encender no válido: $enable');
    }
    if (!(await _api.shizukuState()).granted) {
      return noShizuku;
    }
    Future<int> apply() => switch (network) {
      'wifi' => _api.setWifi(enable),
      'datos' => _api.setMobileData(enable),
      _ => _api.setBluetooth(enable),
    };
    if (!enable && network != 'bluetooth') {
      unawaited(
        Future<void>.delayed(disableDelay, () async {
          try {
            await apply();
          } on Exception {
            return;
          }
        }),
      );
      return {
        'red': network,
        'encendido': false,
        'programado': true,
        'aviso':
            'Se apagará en unos segundos. Si era la única conexión, Jarvis '
            'quedará desconectado hasta que vuelva la red.',
      };
    }
    final code = await apply();
    return {'red': network, 'encendido': enable, 'ok': code == 0};
  }

  Future<Map<String, Object?>> toggle(Map<String, Object?> input) async {
    final option = input['opcion'];
    final enable = input['encender'];
    if (option is! String || !_toggles.contains(option)) {
      throw FormatException('Opción no válida: $option');
    }
    if (enable is! bool) {
      throw FormatException('Valor de encender no válido: $enable');
    }
    if (!(await _api.shizukuState()).granted) {
      return noShizuku;
    }
    Future<int> apply() => switch (option) {
      'modo_avion' => _api.setAirplaneMode(enable),
      'ubicacion' => _api.setLocation(enable),
      'ahorro_bateria' => _api.setBatterySaver(enable),
      _ => _api.setDarkMode(enable),
    };
    if (option == 'modo_avion' && enable) {
      unawaited(
        Future<void>.delayed(disableDelay, () async {
          try {
            await apply();
          } on Exception {
            return;
          }
        }),
      );
      return {
        'opcion': option,
        'encendido': true,
        'programado': true,
        'aviso':
            'El modo avión se activará en unos segundos y Jarvis quedará '
            'desconectado hasta que el usuario lo quite.',
      };
    }
    final code = await apply();
    return {'opcion': option, 'encendido': enable, 'ok': code == 0};
  }

  Future<Map<String, Object?>> bluetoothDevices(
    Map<String, Object?> input,
  ) async {
    if (!(await _api.shizukuState()).granted) {
      return noShizuku;
    }
    final devices = await _api.bluetoothDevices();
    return {
      'dispositivos': [
        for (final device in devices)
          {'nombre': device.name, 'conectado': device.connected},
      ],
    };
  }

  Future<Map<String, Object?>> bluetoothConnect(
    Map<String, Object?> input,
  ) async {
    final name = input['dispositivo'];
    final connect = input['conectar'];
    if (name is! String || PhoneTools.normalize(name).isEmpty) {
      throw FormatException('Dispositivo no válido: $name');
    }
    if (connect is! bool) {
      throw FormatException('Valor de conectar no válido: $connect');
    }
    if (!(await _api.shizukuState()).granted) {
      return noShizuku;
    }
    final devices = await _api.bluetoothDevices();
    final matches = _matchDevices(devices, name);
    if (matches.isEmpty) {
      return {
        'ok': false,
        'mensaje': 'No hay ningún dispositivo emparejado que se llame así.',
        'emparejados': [for (final device in devices) device.name],
      };
    }
    if (matches.length > 1) {
      return {
        'ok': false,
        'mensaje': 'Hay varios dispositivos con ese nombre; pregunta cuál.',
        'opciones': [
          for (final device in matches.take(_maxOptions)) device.name,
        ],
      };
    }
    final device = matches.single;
    if (device.connected == connect) {
      return {'ok': true, 'dispositivo': device.name, 'conectado': connect};
    }
    final code = await _api.setBluetoothConnection(device.address, connect);
    if (code != 0) {
      return {
        'ok': false,
        'dispositivo': device.name,
        'mensaje':
            _bluetoothErrors[code] ??
            'No se pudo. Revisa que el dispositivo esté encendido y cerca.',
      };
    }
    return {'ok': true, 'dispositivo': device.name, 'conectado': connect};
  }

  static List<PairedDevice> _matchDevices(
    List<PairedDevice> devices,
    String query,
  ) {
    final wanted = PhoneTools.normalize(query);
    final exact = [
      for (final device in devices)
        if (PhoneTools.normalize(device.name) == wanted) device,
    ];
    if (exact.isNotEmpty) {
      return exact;
    }
    final words = wanted.split(' ');
    return [
      for (final device in devices)
        if (words.every(PhoneTools.normalize(device.name).contains)) device,
    ];
  }
}

final systemApiProvider = Provider<SystemHostApi>((ref) => SystemHostApi());

final systemToolsProvider = Provider<SystemTools>(
  (ref) => SystemTools(ref.watch(systemApiProvider)),
);

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'system_api.g.dart';

class SystemTools {
  SystemTools(this._api, {this.disableDelay = const Duration(seconds: 2)});

  static const _networks = {'wifi', 'datos', 'bluetooth'};
  static const _noShizuku = {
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
      return _noShizuku;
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
}

final systemApiProvider = Provider<SystemHostApi>((ref) => SystemHostApi());

final systemToolsProvider = Provider<SystemTools>(
  (ref) => SystemTools(ref.watch(systemApiProvider)),
);

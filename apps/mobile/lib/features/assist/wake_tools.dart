import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'wake_api.g.dart';

class WakeTools {
  WakeTools(this._api);

  final WakeHostApi _api;

  Future<Map<String, Object?>> handle(Map<String, Object?> input) async {
    final action = input['accion'];
    try {
      return switch (action) {
        'activar' => describe(await _api.setEnabled(true)),
        'desactivar' => describe(await _api.setEnabled(false)),
        'estado' => describe(await _api.state()),
        _ => throw FormatException('Acción no válida: $action'),
      };
    } on PlatformException catch (error) {
      return {'ok': false, 'mensaje': error.message};
    }
  }

  Future<WakeState> toggle() async {
    final current = await _api.state();
    return _api.setEnabled(!current.enabled);
  }

  static Map<String, Object?> describe(WakeState state) => {
    'activa': state.enabled,
    'escuchando': state.running,
    'palabra': state.customModel ? 'Jarvis' : 'Hey Jarvis',
    if (state.running) ...{
      'nivelAudio': state.audioLevel,
      'puntuacionMaxima': double.parse(state.peakScore.toStringAsFixed(2)),
      'fragmentosAnalizados': state.chunks,
    },
    'error': ?state.error,
  };
}

final wakeApiProvider = Provider<WakeHostApi>((ref) => WakeHostApi());

final wakeToolsProvider = Provider<WakeTools>(
  (ref) => WakeTools(ref.watch(wakeApiProvider)),
);

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'media_api.g.dart';

class MediaTools {
  MediaTools(this._api, {this.settle = const Duration(milliseconds: 500)});

  static const _commands = {
    'reproducir': MediaCommand.play,
    'pausar': MediaCommand.pause,
    'alternar': MediaCommand.toggle,
    'siguiente': MediaCommand.next,
    'anterior': MediaCommand.previous,
  };

  final MediaHostApi _api;
  final Duration settle;

  Future<Map<String, Object?>> control(Map<String, Object?> input) async {
    final action = input['accion'];
    final command = _commands[action];
    if (command == null) {
      throw FormatException('Acción de música no válida: $action');
    }
    await _api.send(command);
    await Future<void>.delayed(settle);
    return {'accion': action, 'sonando': await _api.isPlaying()};
  }

  Future<Map<String, Object?>> volume(Map<String, Object?> input) async {
    final percent = input['porcentaje'];
    if (percent != null && (percent is! int || percent < 0 || percent > 100)) {
      throw FormatException('Porcentaje de volumen no válido: $percent');
    }
    var state = await _api.volume();
    if (percent is int) {
      state = await _api.setVolume((state.max * percent / 100).round());
    }
    return {
      'porcentaje': state.max == 0
          ? 0
          : (state.level * 100 / state.max).round(),
      'nivel': state.level,
      'maximo': state.max,
    };
  }
}

final mediaApiProvider = Provider<MediaHostApi>((ref) => MediaHostApi());

final mediaToolsProvider = Provider<MediaTools>(
  (ref) => MediaTools(ref.watch(mediaApiProvider)),
);

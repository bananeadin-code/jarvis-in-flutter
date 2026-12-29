import 'dart:async';
import 'dart:math';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'device_api.g.dart';
import 'media_tools.dart';
import 'system_api.g.dart';
import 'system_tools.dart';

class PhoneTools {
  PhoneTools(
    this._device,
    this._system, {
    this.isPlaying,
    this.lockDelay = const Duration(seconds: 3),
    this.playCheckDelay = const Duration(seconds: 2),
  });

  static const _ringers = {
    'normal': RingerMode.normal,
    'vibrar': RingerMode.vibrate,
    'silencio': RingerMode.silent,
  };
  static const _dndModes = {
    'desactivado': DndMode.off,
    'prioridad': DndMode.priority,
    'alarmas': DndMode.alarms,
    'silencio_total': DndMode.total,
  };
  static const _networks = {
    ActiveNetwork.none: 'ninguna',
    ActiveNetwork.wifi: 'wifi',
    ActiveNetwork.mobile: 'datos',
    ActiveNetwork.other: 'otra',
  };
  static const _days = {
    'domingo': 1,
    'lunes': 2,
    'martes': 3,
    'miércoles': 4,
    'jueves': 5,
    'viernes': 6,
    'sábado': 7,
  };
  static const _players = {
    'spotify': 'com.spotify.music',
    'youtube_music': 'com.google.android.apps.youtube.music',
  };
  static const _focuses = {
    'cualquiera': MediaFocus.any,
    'playlist': MediaFocus.playlist,
    'artista': MediaFocus.artist,
    'album': MediaFocus.album,
    'cancion': MediaFocus.song,
  };
  static const _withArtist = {
    MediaFocus.any,
    MediaFocus.album,
    MediaFocus.song,
  };
  static const _maxArtist = 100;
  static const _streams = {
    'timbre': AudioStream.ring,
    'alarma': AudioStream.alarm,
    'notificaciones': AudioStream.notification,
    'llamada': AudioStream.call,
  };
  static const _travelModes = {'auto': 'd', 'caminando': 'w', 'bicicleta': 'b'};
  static const _noPolicy = {
    'acceso': false,
    'mensaje':
        'Jarvis no tiene acceso a No molestar. El usuario debe activarlo '
        'desde el menú de Jarvis, en Acceso a No molestar.',
  };
  static const _silent =
      'La app se abrió pero no empezó a sonar. No le digas al usuario que ya '
      'suena; ofrécele intentarlo de otra forma.';
  static const _gamma = 2.2;
  static const _maxLabel = 80;
  static const _maxOptions = 8;

  final DeviceHostApi _device;
  final SystemHostApi _system;
  final Duration lockDelay;
  final Duration playCheckDelay;
  final Future<bool> Function()? isPlaying;

  static int levelFromPercent(int percent, int top) =>
      top <= 0 ? 0 : max(1, (top * pow(percent / 100, _gamma)).round());

  static int percentFromLevel(int level, int top) =>
      top <= 0 ? 0 : (100 * pow((level / top).clamp(0, 1), 1 / _gamma)).round();

  static String normalize(String text) {
    const accents = {
      'á': 'a',
      'é': 'e',
      'í': 'i',
      'ó': 'o',
      'ú': 'u',
      'ü': 'u',
      'ñ': 'n',
    };
    final lower = text.toLowerCase().split('').map((c) => accents[c] ?? c);
    return lower
        .join()
        .replaceAll(RegExp(r'[^a-z0-9 ]'), ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
  }

  Future<Map<String, Object?>> status(Map<String, Object?> input) async {
    final state = await _device.status();
    return {
      'bateria': state.battery,
      'cargando': state.charging,
      'linterna': state.torch,
      'sonido': _nameOf(_ringers, state.ringer),
      'noMolestar': _nameOf(_dndModes, state.dnd),
      'brillo': percentFromLevel(state.brightness, state.brightnessMax),
      'brilloAutomatico': state.autoBrightness,
      'wifi': state.wifi,
      'bluetooth': state.bluetooth,
      'redActiva': _networks[state.network],
      'audioConectado': state.audioOutputs,
      'segundoPlano': state.background,
    };
  }

  Future<Map<String, Object?>> volume(Map<String, Object?> input) async {
    final type = input['tipo'];
    final stream = _streams[type];
    if (stream == null) {
      throw FormatException('Tipo de volumen no válido: $type');
    }
    final percent = input['porcentaje'];
    if (percent != null && (percent is! int || percent < 0 || percent > 100)) {
      throw FormatException('Porcentaje de volumen no válido: $percent');
    }
    var current = await _device.streamVolume(stream);
    if (percent is int) {
      try {
        current = await _device.setStreamVolume(
          stream,
          (current.max * percent / 100).round(),
        );
      } on PlatformException catch (error) {
        if (error.code == 'no_policy') {
          return _noPolicy;
        }
        rethrow;
      }
    }
    return {
      'tipo': type,
      'porcentaje': current.max == 0
          ? 0
          : (current.level * 100 / current.max).round(),
      'nivel': current.level,
      'maximo': current.max,
    };
  }

  Future<Map<String, Object?>> flashlight(Map<String, Object?> input) async {
    final enable = input['encender'];
    if (enable is! bool) {
      throw FormatException('Valor de encender no válido: $enable');
    }
    try {
      await _device.setTorch(enable);
    } on PlatformException catch (error) {
      return {'ok': false, 'mensaje': error.message};
    }
    return {'ok': true, 'linterna': enable};
  }

  Future<Map<String, Object?>> doNotDisturb(Map<String, Object?> input) async {
    final name = input['modo'];
    final mode = _dndModes[name];
    if (mode == null) {
      throw FormatException('Modo de No molestar no válido: $name');
    }
    if (!await _device.hasPolicyAccess()) {
      return _noPolicy;
    }
    await _device.setDnd(mode);
    return {'ok': true, 'noMolestar': name};
  }

  Future<Map<String, Object?>> ringer(Map<String, Object?> input) async {
    final name = input['modo'];
    final mode = _ringers[name];
    if (mode == null) {
      throw FormatException('Modo de sonido no válido: $name');
    }
    try {
      await _device.setRinger(mode);
    } on PlatformException catch (error) {
      if (error.code == 'no_policy') {
        return _noPolicy;
      }
      rethrow;
    }
    return {'ok': true, 'sonido': name};
  }

  Future<Map<String, Object?>> alarm(Map<String, Object?> input) async {
    final hour = _intIn(input, 'hora', 0, 23);
    final minute = _intIn(input, 'minuto', 0, 59);
    final label = _optionalLabel(input);
    final days = input['dias'] ?? const <Object?>[];
    if (days is! List || days.any((day) => !_days.containsKey(day))) {
      throw FormatException('Días no válidos: $days');
    }
    final ok = await _device.setAlarm(hour, minute, label, [
      for (final day in days.toSet()) _days[day]!,
    ]);
    if (!ok) {
      return _noClock;
    }
    return {
      'ok': true,
      'hora':
          '${hour.toString().padLeft(2, '0')}:'
          '${minute.toString().padLeft(2, '0')}',
      'dias': days.isEmpty ? 'una vez' : days.toSet().toList(),
    };
  }

  Future<Map<String, Object?>> timer(Map<String, Object?> input) async {
    final seconds = _intIn(input, 'segundos', 1, 86400);
    final ok = await _device.setTimer(seconds, _optionalLabel(input));
    return ok ? {'ok': true, 'segundos': seconds} : _noClock;
  }

  Future<Map<String, Object?>> openApp(Map<String, Object?> input) async {
    final name = input['nombre'];
    if (name is! String || normalize(name).isEmpty) {
      throw FormatException('Nombre de app no válido: $name');
    }
    final query = normalize(name);
    final apps = await _device.launchableApps();
    final exact = apps.where((app) => normalize(app.label) == query).toList();
    final matches = exact.isNotEmpty
        ? exact
        : apps.where((app) => normalize(app.label).contains(query)).toList();
    if (matches.length == 1) {
      final app = matches.single;
      final opened = await _device.openApp(app.packageName);
      return {'abierta': opened, 'app': app.label};
    }
    if (matches.isEmpty) {
      return {
        'abierta': false,
        'mensaje': 'No hay ninguna app instalada que se llame así.',
      };
    }
    return {
      'abierta': false,
      'mensaje': 'Hay varias apps con ese nombre; pregunta cuál.',
      'opciones': [for (final app in matches.take(_maxOptions)) app.label],
    };
  }

  Future<Map<String, Object?>> playSearch(Map<String, Object?> input) async {
    final query = input['busqueda'];
    if (query is! String || query.trim().isEmpty) {
      throw FormatException('Búsqueda no válida: $query');
    }
    final app = input['app'] ?? 'cualquiera';
    if (app != 'cualquiera' && !_players.containsKey(app)) {
      throw FormatException('App de música no válida: $app');
    }
    final type = input['tipo'] ?? 'cualquiera';
    final focus = _focuses[type];
    if (focus == null) {
      throw FormatException('Tipo de búsqueda no válido: $type');
    }
    final artist = input['artista'];
    if (artist != null && (artist is! String || artist.length > _maxArtist)) {
      throw FormatException('Artista no válido: $artist');
    }
    final byArtist = artist is String && artist.trim().isNotEmpty
        ? artist.trim()
        : null;
    final ok = await _device.playFromSearch(
      query.trim(),
      focus,
      _withArtist.contains(focus) ? byArtist : null,
      _players[app],
    );
    if (!ok) {
      return {
        'ok': false,
        'mensaje': app == 'cualquiera'
            ? 'No hay ninguna app de música que acepte búsquedas.'
            : 'Esa app de música no está instalada.',
      };
    }
    final sounding = await _startedPlaying();
    return {
      'ok': true,
      'busqueda': query.trim(),
      'tipo': type,
      'artista': ?(_withArtist.contains(focus) ? byArtist : null),
      'app': app,
      'sonando': ?sounding,
      if (sounding == false) 'aviso': _silent,
    };
  }

  Future<Map<String, Object?>> navigate(Map<String, Object?> input) async {
    final destination = input['destino'];
    if (destination is! String || destination.trim().isEmpty) {
      throw FormatException('Destino no válido: $destination');
    }
    final mode = input['modo'] ?? 'auto';
    final travel = _travelModes[mode];
    if (travel == null) {
      throw FormatException('Modo de viaje no válido: $mode');
    }
    final ok = await _device.navigate(destination.trim(), travel);
    if (!ok) {
      return {'ok': false, 'mensaje': 'No hay ninguna app de mapas.'};
    }
    return {'ok': true, 'destino': destination.trim(), 'modo': mode};
  }

  Future<Map<String, Object?>> brightness(Map<String, Object?> input) async {
    final percent = input['porcentaje'];
    final automatic = input['automatico'];
    if (percent == null && automatic == null) {
      throw const FormatException('Falta porcentaje o automatico.');
    }
    if (percent != null && (percent is! int || percent < 0 || percent > 100)) {
      throw FormatException('Porcentaje de brillo no válido: $percent');
    }
    if (automatic != null && automatic is! bool) {
      throw FormatException('Valor de automatico no válido: $automatic');
    }
    if (!(await _system.shizukuState()).granted) {
      return SystemTools.noShizuku;
    }
    var code = 0;
    if (percent is int) {
      final top = (await _device.status()).brightnessMax;
      code = await _system.setBrightness(levelFromPercent(percent, top));
    }
    if (automatic is bool && (percent == null || automatic)) {
      code = max(code, await _system.setAutoBrightness(automatic));
    }
    return {
      'ok': code == 0,
      'brillo': ?percent,
      'automatico': automatic ?? false,
    };
  }

  Future<Map<String, Object?>> lockScreen(Map<String, Object?> input) async {
    if (!(await _system.shizukuState()).granted) {
      return SystemTools.noShizuku;
    }
    unawaited(
      Future<void>.delayed(lockDelay, () async {
        try {
          await _system.lockScreen();
        } on Exception {
          return;
        }
      }),
    );
    return {
      'programado': true,
      'aviso': 'La pantalla se bloqueará en unos segundos.',
    };
  }

  Future<bool?> _startedPlaying() async {
    final check = isPlaying;
    if (check == null) {
      return null;
    }
    for (var attempt = 0; attempt < 2; attempt++) {
      await Future<void>.delayed(playCheckDelay);
      if (await check()) {
        return true;
      }
    }
    return false;
  }

  static const _noClock = {
    'ok': false,
    'mensaje':
        'No hay ninguna app de reloj que acepte alarmas o temporizadores.',
  };

  static String? _nameOf<T>(Map<String, T> names, T value) =>
      names.entries.where((entry) => entry.value == value).firstOrNull?.key;

  static int _intIn(Map<String, Object?> input, String key, int min, int max) {
    final value = input[key];
    if (value is! int || value < min || value > max) {
      throw FormatException('Valor de $key no válido: $value');
    }
    return value;
  }

  static String? _optionalLabel(Map<String, Object?> input) {
    final label = input['etiqueta'];
    if (label == null) {
      return null;
    }
    if (label is! String || label.length > _maxLabel) {
      throw FormatException('Etiqueta no válida: $label');
    }
    return label.trim().isEmpty ? null : label.trim();
  }
}

final deviceApiProvider = Provider<DeviceHostApi>((ref) => DeviceHostApi());

final phoneToolsProvider = Provider<PhoneTools>(
  (ref) => PhoneTools(
    ref.watch(deviceApiProvider),
    ref.watch(systemApiProvider),
    isPlaying: ref.watch(mediaApiProvider).isPlaying,
  ),
);

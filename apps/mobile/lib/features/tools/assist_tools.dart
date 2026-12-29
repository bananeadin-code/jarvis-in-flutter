import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'assist_api.g.dart';

class AssistTools {
  AssistTools(this._api, {DateTime Function()? clock})
    : _clock = clock ?? DateTime.now;

  static const maxText = 200;
  static const maxDays = 14;
  static const _horizon = Duration(days: 366);
  static const _noCalendar = {
    'permiso': false,
    'mensaje':
        'Jarvis no tiene permiso para usar el calendario. El usuario puede '
        'darlo desde el menú de Jarvis, en Permisos de llamadas y contactos.',
  };

  final AssistHostApi _api;
  final DateTime Function() _clock;

  Future<Map<String, Object?>> driving(Map<String, Object?> input) async {
    final action = input['accion'];
    switch (action) {
      case 'activar':
        return _describeDriving(await _api.setDriving(true));
      case 'desactivar':
        return _describeDriving(await _api.setDriving(false));
      case 'estado':
        return _describeDriving(await _api.drivingState());
      case 'guardar_coche':
        final car = await _api.rememberCurrentCar();
        if (car == null) {
          return {
            'ok': false,
            'mensaje':
                'No hay ningún audio Bluetooth conectado. El usuario debe '
                'estar conectado al coche para guardarlo.',
          };
        }
        return {'ok': true, 'coche': car, ...?(await _driving())};
      case 'olvidar_coche':
        await _api.forgetCar();
        return {'ok': true, 'coche': null};
      default:
        throw FormatException('Acción no válida: $action');
    }
  }

  Future<Map<String, Object?>> addReminder(Map<String, Object?> input) async {
    final message = _text(input, 'mensaje', maxText);
    final minutes = input['en_minutos'];
    final at = input['fecha_hora'];
    final DateTime when;
    if (minutes != null) {
      if (minutes is! int || minutes < 1 || minutes > 60 * 24 * 30) {
        throw FormatException('Minutos no válidos: $minutes');
      }
      when = _clock().add(Duration(minutes: minutes));
    } else if (at is String) {
      when = _date(at);
    } else {
      throw const FormatException('Falta en_minutos o fecha_hora.');
    }
    final now = _clock();
    if (!when.isAfter(now) || when.difference(now) > _horizon) {
      throw FormatException('La hora del recordatorio no es válida: $when');
    }
    final reminder = await _api.addReminder(
      message,
      when.millisecondsSinceEpoch,
    );
    return {
      'ok': true,
      ..._describeReminder(reminder),
      if (!await _api.hasNotificationPermission())
        'aviso':
            'Sin permiso de notificaciones solo sonará en voz con audífonos '
            'o en el coche; el usuario puede darlo en Permisos de llamadas y '
            'contactos.',
    };
  }

  Future<Map<String, Object?>> reminders(Map<String, Object?> input) async {
    final all = await _api.reminders();
    return {
      'recordatorios': [
        for (final reminder in all) _describeReminder(reminder),
      ],
    };
  }

  Future<Map<String, Object?>> cancelReminder(
    Map<String, Object?> input,
  ) async {
    final id = _text(input, 'id', 40);
    return {'cancelado': await _api.cancelReminder(id), 'id': id};
  }

  Future<Map<String, Object?>> events(Map<String, Object?> input) async {
    final days = input['dias'] ?? 1;
    if (days is! int || days < 1 || days > maxDays) {
      throw FormatException('Días no válidos: $days');
    }
    final from = input['desde'];
    final now = _clock();
    final start = from is String
        ? _date(from)
        : DateTime(now.year, now.month, now.day);
    final end = start.add(Duration(days: days));
    final List<CalendarEvent> found;
    try {
      found = await _api.events(
        start.millisecondsSinceEpoch,
        end.millisecondsSinceEpoch,
      );
    } on PlatformException catch (error) {
      if (error.code == 'no_permission') {
        return _noCalendar;
      }
      rethrow;
    }
    return {
      'desde': _format(start),
      'hasta': _format(end),
      'eventos': [for (final event in found) _describeEvent(event)],
    };
  }

  Future<Map<String, Object?>> addEvent(Map<String, Object?> input) async {
    final title = _text(input, 'titulo', maxText);
    final allDay = input['todo_el_dia'] ?? false;
    if (allDay is! bool) {
      throw FormatException('Valor de todo_el_dia no válido: $allDay');
    }
    final start = _date(_text(input, 'inicio', 40));
    final rawEnd = input['fin'];
    final place = input['lugar'];
    if (place != null && (place is! String || place.length > maxText)) {
      throw FormatException('Lugar no válido: $place');
    }
    final int startMillis;
    final int endMillis;
    if (allDay) {
      final day = DateTime.utc(start.year, start.month, start.day);
      startMillis = day.millisecondsSinceEpoch;
      endMillis = day.add(const Duration(days: 1)).millisecondsSinceEpoch;
    } else {
      final end = rawEnd is String
          ? _date(rawEnd)
          : start.add(const Duration(hours: 1));
      if (!end.isAfter(start)) {
        throw const FormatException('El fin debe ser después del inicio.');
      }
      startMillis = start.millisecondsSinceEpoch;
      endMillis = end.millisecondsSinceEpoch;
    }
    final CalendarEvent event;
    try {
      event = await _api.addEvent(
        title,
        startMillis,
        endMillis,
        allDay,
        (place as String?)?.trim(),
      );
    } on PlatformException catch (error) {
      if (error.code == 'no_permission') {
        return _noCalendar;
      }
      return {'ok': false, 'mensaje': error.message};
    }
    return {'ok': true, ..._describeEvent(event)};
  }

  Future<Map<String, Object?>?> _driving() async =>
      _describeDriving(await _api.drivingState());

  Map<String, Object?> _describeDriving(DrivingState state) => {
    'modoManejo': state.active,
    'manual': state.manual,
    'coche': state.carName,
    'cocheConectado': state.carConnected,
  };

  Map<String, Object?> _describeReminder(Reminder reminder) => {
    'id': reminder.id,
    'mensaje': reminder.message,
    'cuando': _format(DateTime.fromMillisecondsSinceEpoch(reminder.at)),
  };

  Map<String, Object?> _describeEvent(CalendarEvent event) {
    final start = DateTime.fromMillisecondsSinceEpoch(
      event.start,
      isUtc: event.allDay,
    );
    final end = DateTime.fromMillisecondsSinceEpoch(
      event.end,
      isUtc: event.allDay,
    );
    return {
      'titulo': event.title,
      if (event.allDay) ...{
        'todoElDia': true,
        'dia': _format(start).substring(0, 10),
      } else ...{
        'inicio': _format(start),
        'fin': _format(end),
      },
      'lugar': ?event.location,
      'calendario': ?event.calendar,
    };
  }

  static String _format(DateTime time) =>
      '${time.year.toString().padLeft(4, '0')}-'
      '${_two(time.month)}-${_two(time.day)}T'
      '${_two(time.hour)}:${_two(time.minute)}';

  static String _two(int value) => value.toString().padLeft(2, '0');

  static DateTime _date(String raw) {
    final parsed = DateTime.tryParse(raw.trim());
    if (parsed == null) {
      throw FormatException('Fecha no válida: $raw');
    }
    return parsed.isUtc ? parsed.toLocal() : parsed;
  }

  static String _text(Map<String, Object?> input, String key, int maxLength) {
    final value = input[key];
    if (value is! String || value.trim().isEmpty || value.length > maxLength) {
      throw FormatException('Valor de $key no válido: $value');
    }
    return value.trim();
  }
}

final assistApiProvider = Provider<AssistHostApi>((ref) => AssistHostApi());

final assistToolsProvider = Provider<AssistTools>(
  (ref) => AssistTools(ref.watch(assistApiProvider)),
);

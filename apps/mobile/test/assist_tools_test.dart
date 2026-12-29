import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jarvis_in_flutter/features/tools/assist_api.g.dart';
import 'package:jarvis_in_flutter/features/tools/assist_tools.dart';

final now = DateTime(2026, 12, 29, 18);

class FakeAssistApi extends Fake implements AssistHostApi {
  var driving = DrivingState(active: false, manual: false, carConnected: false);
  String? connectedCar = 'Mazda 3';
  var calendarAccess = true;
  var notifications = true;
  final saved = <Reminder>[];
  final calls = <String>[];
  var calendar = <CalendarEvent>[];

  @override
  Future<DrivingState> drivingState() async => driving;

  @override
  Future<DrivingState> setDriving(bool active) async {
    calls.add('driving $active');
    return driving = DrivingState(
      active: active,
      manual: active,
      carConnected: driving.carConnected,
      carName: driving.carName,
    );
  }

  @override
  Future<String?> rememberCurrentCar() async {
    final car = connectedCar;
    if (car != null) {
      driving = DrivingState(
        active: true,
        manual: false,
        carConnected: true,
        carName: car,
      );
    }
    return car;
  }

  @override
  Future<void> forgetCar() async => calls.add('forget');

  @override
  Future<bool> hasNotificationPermission() async => notifications;

  @override
  Future<Reminder> addReminder(String message, int at) async {
    final reminder = Reminder(id: 'r${saved.length}', message: message, at: at);
    saved.add(reminder);
    return reminder;
  }

  @override
  Future<List<Reminder>> reminders() async => saved;

  @override
  Future<bool> cancelReminder(String id) async {
    final before = saved.length;
    saved.removeWhere((reminder) => reminder.id == id);
    return saved.length < before;
  }

  @override
  Future<List<CalendarEvent>> events(int from, int to) async {
    if (!calendarAccess) {
      throw PlatformException(code: 'no_permission');
    }
    calls.add('events $from $to');
    return calendar;
  }

  @override
  Future<CalendarEvent> addEvent(
    String title,
    int start,
    int end,
    bool allDay,
    String? location,
  ) async {
    if (!calendarAccess) {
      throw PlatformException(code: 'no_permission');
    }
    calls.add('add $title $start $end $allDay $location');
    return CalendarEvent(
      title: title,
      start: start,
      end: end,
      allDay: allDay,
      location: location,
      calendar: 'Personal',
    );
  }
}

void main() {
  late FakeAssistApi api;
  late AssistTools tools;

  setUp(() {
    api = FakeAssistApi();
    tools = AssistTools(api, clock: () => now);
  });

  test('el modo manejo se activa, consulta y desactiva por voz', () async {
    expect(await tools.driving({'accion': 'activar'}), {
      'modoManejo': true,
      'manual': true,
      'coche': null,
      'cocheConectado': false,
    });
    expect((await tools.driving({'accion': 'estado'}))['modoManejo'], isTrue);
    await tools.driving({'accion': 'desactivar'});

    expect(api.calls, ['driving true', 'driving false']);
    await expectLater(
      tools.driving({'accion': 'volar'}),
      throwsA(isA<FormatException>()),
    );
  });

  test('guarda el coche conectado y explica si no hay ninguno', () async {
    final saved = await tools.driving({'accion': 'guardar_coche'});
    expect(saved['ok'], isTrue);
    expect(saved['coche'], 'Mazda 3');
    expect(saved['cocheConectado'], isTrue);

    api.connectedCar = null;
    final missing = await tools.driving({'accion': 'guardar_coche'});
    expect(missing['ok'], isFalse);
    expect(missing['mensaje'], contains('conectado al coche'));
  });

  test('un recordatorio en minutos o a una hora concreta', () async {
    expect(
      await tools.addReminder({
        'mensaje': 'comprar gasolina',
        'en_minutos': 20,
      }),
      {
        'ok': true,
        'id': 'r0',
        'mensaje': 'comprar gasolina',
        'cuando': '2026-12-29T18:20',
      },
    );
    expect(
      (await tools.addReminder({
        'mensaje': 'llamar al dentista',
        'fecha_hora': '2026-12-30T09:30',
      }))['cuando'],
      '2026-12-30T09:30',
    );
    expect((await tools.reminders({}))['recordatorios'] as List, hasLength(2));
    expect(await tools.cancelReminder({'id': 'r0'}), {
      'cancelado': true,
      'id': 'r0',
    });
  });

  test('rechaza recordatorios en el pasado o sin hora', () async {
    await expectLater(
      tools.addReminder({'mensaje': 'x', 'fecha_hora': '2026-12-29T10:00'}),
      throwsA(isA<FormatException>()),
    );
    await expectLater(
      tools.addReminder({'mensaje': 'x'}),
      throwsA(isA<FormatException>()),
    );
    await expectLater(
      tools.addReminder({'mensaje': 'x', 'en_minutos': 0}),
      throwsA(isA<FormatException>()),
    );
    expect(api.saved, isEmpty);
  });

  test('avisa si faltan las notificaciones para el recordatorio', () async {
    api.notifications = false;

    final result = await tools.addReminder({
      'mensaje': 'sacar la basura',
      'en_minutos': 5,
    });

    expect(result['ok'], isTrue);
    expect(result['aviso'], contains('Permisos de llamadas y contactos'));
  });

  test('lee los eventos desde hoy y los describe en hora local', () async {
    api.calendar = [
      CalendarEvent(
        title: 'Dentista',
        start: DateTime(2026, 12, 30, 9, 30).millisecondsSinceEpoch,
        end: DateTime(2026, 12, 30, 10, 30).millisecondsSinceEpoch,
        allDay: false,
        location: 'Clínica',
        calendar: 'Personal',
      ),
      CalendarEvent(
        title: 'Año nuevo',
        start: DateTime.utc(2027, 1, 1).millisecondsSinceEpoch,
        end: DateTime.utc(2027, 1, 2).millisecondsSinceEpoch,
        allDay: true,
      ),
    ];

    final result = await tools.events({'dias': 3});

    expect(result['desde'], '2026-12-29T00:00');
    expect(result['hasta'], '2027-01-01T00:00');
    expect(result['eventos'], [
      {
        'titulo': 'Dentista',
        'inicio': '2026-12-30T09:30',
        'fin': '2026-12-30T10:30',
        'lugar': 'Clínica',
        'calendario': 'Personal',
      },
      {'titulo': 'Año nuevo', 'todoElDia': true, 'dia': '2027-01-01'},
    ]);
  });

  test('crea eventos de una hora por defecto o de todo el día', () async {
    final event = await tools.addEvent({
      'titulo': 'Junta',
      'inicio': '2026-12-31T11:00',
    });
    expect(event['inicio'], '2026-12-31T11:00');
    expect(event['fin'], '2026-12-31T12:00');

    await tools.addEvent({
      'titulo': 'Viaje',
      'inicio': '2027-01-03',
      'todo_el_dia': true,
      'lugar': 'Puebla',
    });
    expect(
      api.calls.last,
      'add Viaje ${DateTime.utc(2027, 1, 3).millisecondsSinceEpoch} '
      '${DateTime.utc(2027, 1, 4).millisecondsSinceEpoch} true Puebla',
    );

    await expectLater(
      tools.addEvent({
        'titulo': 'Mal',
        'inicio': '2026-12-31T11:00',
        'fin': '2026-12-31T10:00',
      }),
      throwsA(isA<FormatException>()),
    );
  });

  test('sin permiso de calendario explica dónde darlo', () async {
    api.calendarAccess = false;

    expect(
      (await tools.events({}))['mensaje'],
      contains('Permisos de llamadas y contactos'),
    );
    expect(
      (await tools.addEvent({
        'titulo': 'Junta',
        'inicio': '2026-12-31T11:00',
      }))['permiso'],
      isFalse,
    );
  });
}

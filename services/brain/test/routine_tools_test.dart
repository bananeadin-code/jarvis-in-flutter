import 'dart:convert';
import 'dart:io';

import 'package:jarvis_brain/jarvis_brain.dart';
import 'package:test/test.dart';

class FakeContext implements ServerToolContext {
  final calls = <String>[];
  final failing = <String>{};

  @override
  bool needsApproval(String name, Map<String, Object?> input) =>
      name == 'whatsapp_send';

  @override
  Future<Map<String, Object?>> call(
    String name,
    Map<String, Object?> input,
  ) async {
    calls.add('$name ${jsonEncode(input)}');
    if (failing.contains(name)) {
      throw const ServerToolException('Shizuku no está activo.');
    }
    return {'ok': true};
  }
}

void main() {
  late Directory home;
  late RoutineStore store;
  late RoutineTools tools;
  late FakeContext context;

  const night = {
    'nombre': 'Buenas noches',
    'pasos': [
      {
        'herramienta': 'alarm_set',
        'entrada': {'hora': 7, 'minuto': 0},
      },
      {
        'herramienta': 'dnd_set',
        'entrada': {'modo': 'alarmas'},
      },
      {
        'herramienta': 'whatsapp_send',
        'entrada': {'contacto': 'Ana', 'texto': 'Buenas noches'},
      },
      {
        'herramienta': 'brightness_set',
        'entrada': {'porcentaje': 10},
      },
    ],
  };

  setUp(() {
    home = Directory.systemTemp.createTempSync('jarvis-routines-');
    store = RoutineStore(File('${home.path}/routines.json'));
    tools = RoutineTools(store, knows: (name) => deviceTools[name] != null);
    context = FakeContext();
  });

  tearDown(() => home.deleteSync(recursive: true));

  test('guarda una rutina y la lista con sus pasos', () async {
    expect(await tools.save(night), {
      'ok': true,
      'rutina': 'Buenas noches',
      'pasos': 4,
    });

    expect(await tools.list({}), {
      'rutinas': [
        {
          'nombre': 'Buenas noches',
          'pasos': ['alarm_set', 'dnd_set', 'whatsapp_send', 'brightness_set'],
        },
      ],
    });
    expect(store.all().single.steps.first.input, {'hora': 7, 'minuto': 0});
  });

  test(
    'ejecuta los pasos libres y deja pendientes los que se confirman',
    () async {
      await tools.save(night);
      context.failing.add('brightness_set');

      final result = await tools.run({'nombre': 'buenas NOCHES'}, context);

      expect(context.calls, [
        'alarm_set {"hora":7,"minuto":0}',
        'dnd_set {"modo":"alarmas"}',
        'brightness_set {"porcentaje":10}',
      ]);
      expect(result['hechos'], [
        {
          'herramienta': 'alarm_set',
          'resultado': {'ok': true},
        },
        {
          'herramienta': 'dnd_set',
          'resultado': {'ok': true},
        },
        {'herramienta': 'brightness_set', 'error': 'Shizuku no está activo.'},
      ]);
      expect(result['pendientes'], [
        {
          'herramienta': 'whatsapp_send',
          'entrada': {'contacto': 'Ana', 'texto': 'Buenas noches'},
        },
      ]);
      expect(result['aviso'], contains('pedirá confirmación'));
    },
  );

  test(
    'rechaza herramientas desconocidas o rutinas dentro de rutinas',
    () async {
      await expectLater(
        tools.save({
          'nombre': 'Rara',
          'pasos': [
            {'herramienta': 'borrar_todo', 'entrada': <String, Object?>{}},
          ],
        }),
        throwsA(isA<FormatException>()),
      );
      await expectLater(
        tools.save({
          'nombre': 'Bucle',
          'pasos': [
            {
              'herramienta': 'routine_run',
              'entrada': {'nombre': 'Bucle'},
            },
          ],
        }),
        throwsA(isA<FormatException>()),
      );
      await expectLater(
        tools.save({'nombre': 'Vacía', 'pasos': <Object?>[]}),
        throwsA(isA<FormatException>()),
      );
      expect(store.all(), isEmpty);
    },
  );

  test('guardar con el mismo nombre reemplaza y borrar la quita', () async {
    await tools.save(night);
    await tools.save({
      'nombre': 'buenas noches',
      'pasos': [
        {
          'herramienta': 'flashlight_set',
          'entrada': {'encender': false},
        },
      ],
    });

    expect(store.all(), hasLength(1));
    expect(store.all().single.steps.single.tool, 'flashlight_set');

    expect(await tools.delete({'nombre': 'Buenas noches'}), {
      'borrada': true,
      'rutina': 'Buenas noches',
    });
    expect(store.all(), isEmpty);
  });

  test('una rutina inexistente se explica con las que hay', () async {
    await tools.save(night);

    final result = await tools.run({'nombre': 'Llegué a casa'}, context);

    expect(result['ok'], isFalse);
    expect(result['rutinas'], ['Buenas noches']);
    expect(context.calls, isEmpty);
  });

  test('guardar pide confirmación y se resume con sus pasos', () {
    final save = RoutineTools.definitions.first;

    expect(save.name, 'routine_save');
    expect(save.risk, RiskLevel.confirm);
    expect(
      save.summary(night),
      'Guardar la rutina «Buenas noches» con 4 pasos: alarm_set, dnd_set, '
      'whatsapp_send, brightness_set',
    );
    for (final definition in RoutineTools.definitions) {
      expect(definition.inputSchema['additionalProperties'], isFalse);
    }
  });
}

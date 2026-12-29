import 'dart:convert';
import 'dart:io';

import '../tools/server_tools.dart';
import '../tools/tool_registry.dart';

class RoutineStep {
  const RoutineStep(this.tool, this.input);

  final String tool;
  final Map<String, Object?> input;

  Map<String, Object?> toJson() => {'herramienta': tool, 'entrada': input};
}

class Routine {
  const Routine(this.name, this.steps);

  final String name;
  final List<RoutineStep> steps;

  Map<String, Object?> toJson() => {
    'nombre': name,
    'pasos': [for (final step in steps) step.toJson()],
  };
}

class RoutineStore {
  RoutineStore(this.file);

  final File file;

  List<Routine> all() {
    if (!file.existsSync()) {
      return const [];
    }
    try {
      final decoded = jsonDecode(file.readAsStringSync());
      final routines = (decoded as Map<String, Object?>)['rutinas'];
      if (routines is! List) {
        return const [];
      }
      return [
        for (final raw in routines.whereType<Map<String, Object?>>())
          if (RoutineTools.parse(raw['nombre'], raw['pasos'])
              case final Routine routine)
            routine,
      ];
    } on Object {
      return const [];
    }
  }

  Routine? find(String name) {
    final wanted = RoutineTools.normalize(name);
    for (final routine in all()) {
      if (RoutineTools.normalize(routine.name) == wanted) {
        return routine;
      }
    }
    return null;
  }

  void save(Routine routine) {
    final wanted = RoutineTools.normalize(routine.name);
    _write([
      for (final existing in all())
        if (RoutineTools.normalize(existing.name) != wanted) existing,
      routine,
    ]);
  }

  bool delete(String name) {
    final wanted = RoutineTools.normalize(name);
    final current = all();
    final kept = [
      for (final routine in current)
        if (RoutineTools.normalize(routine.name) != wanted) routine,
    ];
    if (kept.length == current.length) {
      return false;
    }
    _write(kept);
    return true;
  }

  void _write(List<Routine> routines) {
    file.parent.createSync(recursive: true);
    final temporary = File('${file.path}.tmp');
    temporary.writeAsStringSync(
      const JsonEncoder.withIndent('  ').convert({
        'rutinas': [for (final routine in routines) routine.toJson()],
      }),
      flush: true,
    );
    temporary.renameSync(file.path);
  }
}

String _saveSummary(Map<String, Object?> input) {
  final steps = input['pasos'];
  final names = steps is List
      ? [
          for (final step in steps.whereType<Map<String, Object?>>())
            '${step['herramienta']}',
        ]
      : const <String>[];
  return 'Guardar la rutina «${input['nombre']}» con ${names.length} pasos: '
      '${names.join(', ')}';
}

const _nameSchema = {
  'type': 'string',
  'maxLength': RoutineTools.maxName,
  'description': 'El nombre de la rutina, como «buenas noches».',
};

const _saveDefinition = ToolDefinition(
  name: 'routine_save',
  description:
      'Guarda una rutina del usuario: un nombre y una lista ordenada de pasos, '
      'cada uno con una herramienta del catálogo y su entrada exacta. Si ya '
      'existe una con ese nombre, la reemplaza. Úsala solo cuando el usuario '
      'pida crear o cambiar una rutina. El teléfono pide confirmación con '
      'los pasos.',
  risk: RiskLevel.confirm,
  summarize: _saveSummary,
  inputSchema: {
    'type': 'object',
    'properties': {
      'nombre': _nameSchema,
      'pasos': {
        'type': 'array',
        'minItems': 1,
        'maxItems': RoutineTools.maxSteps,
        'items': {
          'type': 'object',
          'properties': {
            'herramienta': {'type': 'string'},
            'entrada': {'type': 'object'},
          },
          'required': ['herramienta', 'entrada'],
          'additionalProperties': false,
        },
      },
    },
    'required': ['nombre', 'pasos'],
    'additionalProperties': false,
  },
);

const _listDefinition = ToolDefinition(
  name: 'routine_list',
  description: 'Lista las rutinas guardadas del usuario con sus pasos.',
  risk: RiskLevel.free,
);

const _runDefinition = ToolDefinition(
  name: 'routine_run',
  description:
      'Ejecuta una rutina guardada cuando el usuario dice su nombre, como '
      '«buenas noches» o «modo manejo». Los pasos que no necesitan '
      'confirmación se hacen al momento; los que sí la necesitan vuelven en '
      'pendientes y debes llamarlos tú, uno por uno, con su herramienta y '
      'entrada, para que el usuario los confirme. Después cuenta en pocas '
      'palabras qué se hizo.',
  risk: RiskLevel.free,
  inputSchema: {
    'type': 'object',
    'properties': {'nombre': _nameSchema},
    'required': ['nombre'],
    'additionalProperties': false,
  },
);

const _deleteDefinition = ToolDefinition(
  name: 'routine_delete',
  description: 'Borra una rutina guardada del usuario por su nombre.',
  risk: RiskLevel.free,
  inputSchema: {
    'type': 'object',
    'properties': {'nombre': _nameSchema},
    'required': ['nombre'],
    'additionalProperties': false,
  },
);

class RoutineTools {
  RoutineTools(this._store, {required this.knows});

  static const maxName = 40;
  static const maxSteps = 10;
  static const _maxResult = 400;

  final RoutineStore _store;
  final bool Function(String name) knows;

  static List<ToolDefinition> get definitions => const [
    _saveDefinition,
    _listDefinition,
    _runDefinition,
    _deleteDefinition,
  ];

  List<ServerTool> get tools => [
    ServerTool(definition: _saveDefinition, run: save),
    ServerTool(definition: _listDefinition, run: list),
    ServerTool(definition: _runDefinition, run: run),
    ServerTool(definition: _deleteDefinition, run: delete),
  ];

  Future<Map<String, Object?>> save(
    Map<String, Object?> input, [
    ServerToolContext? context,
  ]) async {
    final routine = parse(input['nombre'], input['pasos']);
    if (routine == null) {
      throw const FormatException('La rutina no es válida.');
    }
    final unknown = [
      for (final step in routine.steps)
        if (!knows(step.tool) || step.tool.startsWith(routinePrefix)) step.tool,
    ];
    if (unknown.isNotEmpty) {
      throw FormatException(
        'Estas herramientas no se pueden usar en una rutina: '
        '${unknown.join(', ')}.',
      );
    }
    _store.save(routine);
    return {'ok': true, 'rutina': routine.name, 'pasos': routine.steps.length};
  }

  Future<Map<String, Object?>> list(
    Map<String, Object?> input, [
    ServerToolContext? context,
  ]) async {
    return {
      'rutinas': [
        for (final routine in _store.all())
          {
            'nombre': routine.name,
            'pasos': [for (final step in routine.steps) step.tool],
          },
      ],
    };
  }

  Future<Map<String, Object?>> run(
    Map<String, Object?> input, [
    ServerToolContext? context,
  ]) async {
    final name = _name(input['nombre']);
    final routine = _store.find(name);
    if (routine == null) {
      return {
        'ok': false,
        'mensaje': 'No hay ninguna rutina llamada «$name».',
        'rutinas': [for (final saved in _store.all()) saved.name],
      };
    }
    if (context == null) {
      throw const ServerToolException('No se puede ejecutar la rutina aquí.');
    }
    final done = <Map<String, Object?>>[];
    final pending = <Map<String, Object?>>[];
    for (final step in routine.steps) {
      if (context.needsApproval(step.tool, step.input)) {
        pending.add(step.toJson());
        continue;
      }
      try {
        final output = await context.call(step.tool, step.input);
        done.add({'herramienta': step.tool, 'resultado': _shorten(output)});
      } on ServerToolException catch (error) {
        done.add({'herramienta': step.tool, 'error': error.message});
      }
    }
    return {
      'ok': true,
      'rutina': routine.name,
      'hechos': done,
      if (pending.isNotEmpty) ...{
        'pendientes': pending,
        'aviso':
            'Llama tú a cada paso pendiente con su herramienta y entrada; '
            'cada uno pedirá confirmación al usuario.',
      },
    };
  }

  Future<Map<String, Object?>> delete(
    Map<String, Object?> input, [
    ServerToolContext? context,
  ]) async {
    final name = _name(input['nombre']);
    return {'borrada': _store.delete(name), 'rutina': name};
  }

  static Routine? parse(Object? name, Object? steps) {
    if (name is! String ||
        name.trim().isEmpty ||
        name.length > maxName ||
        steps is! List ||
        steps.isEmpty ||
        steps.length > maxSteps) {
      return null;
    }
    final parsed = <RoutineStep>[];
    for (final raw in steps) {
      if (raw is! Map<String, Object?>) {
        return null;
      }
      final tool = raw['herramienta'];
      final input = raw['entrada'] ?? const <String, Object?>{};
      if (tool is! String || tool.isEmpty || input is! Map<String, Object?>) {
        return null;
      }
      parsed.add(RoutineStep(tool, input));
    }
    return Routine(name.trim(), parsed);
  }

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
    return text
        .toLowerCase()
        .split('')
        .map((char) => accents[char] ?? char)
        .join()
        .replaceAll(RegExp(r'[^a-z0-9 ]'), ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
  }

  static String _name(Object? value) {
    if (value is! String || value.trim().isEmpty || value.length > maxName) {
      throw FormatException('Nombre de rutina no válido: $value');
    }
    return value.trim();
  }

  static Object? _shorten(Map<String, Object?> output) {
    final encoded = jsonEncode(output);
    return encoded.length <= _maxResult
        ? output
        : '${encoded.substring(0, _maxResult)}…';
  }
}

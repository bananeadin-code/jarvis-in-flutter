import 'package:jarvis_brain/jarvis_brain.dart';
import 'package:test/test.dart';

class FakeProvider implements ModelProvider {
  FakeProvider(
    this.name, {
    this.available = true,
    this.failAfterText,
    this.error,
  });

  @override
  final String name;
  final bool available;
  final bool? failAfterText;
  final Exception? error;
  int calls = 0;

  @override
  bool get isAvailable => available;

  @override
  Stream<ModelEvent> stream(ModelRequest request) async* {
    calls++;
    if (failAfterText == true) {
      yield const TextDelta('Hola');
    }
    if (error != null) {
      throw error!;
    }
    yield TextDelta(name);
    yield TurnCompleted(
      ModelTurn(
        provider: name,
        model: 'modelo',
        content: [
          {'type': 'text', 'text': name},
        ],
        stopReason: 'end_turn',
        usage: const ModelUsage(),
      ),
    );
  }

  @override
  void close() {}
}

const request = ModelRequest(system: 'sistema', messages: []);

class ToolThenFailProvider implements ModelProvider {
  @override
  String get name => 'suscripcion';

  @override
  bool get isAvailable => true;

  @override
  Stream<ModelEvent> stream(ModelRequest request) async* {
    await request.runTool!('device_time', const {});
    throw Exception('se cayó');
  }

  @override
  void close() {}
}

String providerOf(List<ModelEvent> events) {
  return events.whereType<TurnCompleted>().single.turn.provider;
}

void main() {
  test('usa el principal cuando funciona', () async {
    final primary = FakeProvider('suscripcion');
    final fallback = FakeProvider('api');
    final log = StringBuffer();

    final events = await FallbackProvider(
      primary,
      fallback,
      log: log,
    ).stream(request).toList();

    expect(providerOf(events), 'suscripcion');
    expect(fallback.calls, 0);
    expect(log.toString(), isEmpty);
  });

  test('pasa al respaldo si el principal falla antes de responder', () async {
    final primary = FakeProvider(
      'suscripcion',
      error: const ClaudeCodeException('limite'),
    );
    final fallback = FakeProvider('api');
    final log = StringBuffer();

    final events = await FallbackProvider(
      primary,
      fallback,
      log: log,
    ).stream(request).toList();

    expect(providerOf(events), 'api');
    expect(log.toString(), contains('primary_failed'));
  });

  test('no repite la respuesta si el principal falla a mitad', () async {
    final primary = FakeProvider(
      'suscripcion',
      failAfterText: true,
      error: const ClaudeCodeException('corte'),
    );
    final fallback = FakeProvider('api');

    await expectLater(
      FallbackProvider(
        primary,
        fallback,
        log: StringBuffer(),
      ).stream(request).toList(),
      throwsA(isA<ClaudeCodeException>()),
    );
    expect(fallback.calls, 0);
  });

  test('salta el principal si no está disponible', () async {
    final primary = FakeProvider('suscripcion', available: false);
    final fallback = FakeProvider('api');
    final log = StringBuffer();

    final events = await FallbackProvider(
      primary,
      fallback,
      log: log,
    ).stream(request).toList();

    expect(primary.calls, 0);
    expect(providerOf(events), 'api');
    expect(log.toString(), contains('primary_unavailable'));
  });

  test('no repite con el respaldo si ya se usó una herramienta', () async {
    final fallback = FakeProvider('api');
    var executed = 0;

    final stream =
        FallbackProvider(
          ToolThenFailProvider(),
          fallback,
          log: StringBuffer(),
        ).stream(
          request.withToolExecutor((name, input) async {
            executed++;
            return const ToolOutcome('{}');
          }),
        );

    await expectLater(stream.toList(), throwsException);
    expect(executed, 1);
    expect(fallback.calls, 0);
  });
}

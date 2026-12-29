import 'dart:async';
import 'dart:convert';

import 'package:jarvis_brain/jarvis_brain.dart';
import 'package:jarvis_protocol/jarvis_protocol.dart';
import 'package:test/test.dart';

import 'support/scripted_provider.dart';

ModelTurn toolTurn(String name) {
  return ModelTurn(
    provider: 'guion',
    model: 'modelo-de-prueba',
    content: [
      {
        'type': 'tool_use',
        'id': 'toolu_1',
        'name': name,
        'input': <String, Object?>{},
      },
    ],
    stopReason: 'tool_use',
    usage: const ModelUsage(),
  );
}

Map<String, Object?> toolBlock(ModelRequest request) {
  final content = request.messages[2]['content']! as List<Object?>;
  return content.single! as Map<String, Object?>;
}

void main() {
  late StreamController<Object?> frames;
  late List<ServerMessage> sent;
  late ScriptedProvider provider;

  ConversationSession start(ToolRegistry tools, {Duration? timeout}) {
    frames = StreamController<Object?>();
    sent = [];
    final session = ConversationSession(
      provider: provider,
      system: 'sistema',
      deviceName: 'Galaxy A53',
      send: (String frame) => sent.add(ServerMessage.decode(frame)),
      tools: tools,
      toolTimeout: timeout ?? const Duration(seconds: 5),
      log: StringBuffer(),
    );
    unawaited(session.run(frames.stream));
    return session;
  }

  setUp(() {
    provider = ScriptedProvider((request) {
      if (provider.requests.length == 1) {
        return Stream.value(TurnCompleted(toolTurn('device_time')));
      }
      return answer('Son las diez, señor.');
    });
  });

  test('pide la herramienta al teléfono y responde con el resultado', () async {
    final session = start(deviceTools);

    frames.add(const UserMessage(id: 'm1', text: '¿Qué hora es?').encode());
    await pumpEventQueue();

    final request = sent.whereType<ToolRequest>().single;
    expect(request.name, 'device_time');
    expect(request.replyTo, 'm1');

    frames.add(
      ToolResult(callId: request.callId, output: {'hora': '10:00'}).encode(),
    );
    await pumpEventQueue();

    expect(sent.whereType<AssistantDone>().single.text, 'Son las diez, señor.');
    final block = toolBlock(provider.requests.last);
    expect(jsonDecode(block['content']! as String), {'hora': '10:00'});
    expect(session.history, hasLength(4));
    await frames.close();
  });

  test('el motor de políticas bloquea sin preguntar al teléfono', () async {
    start(
      ToolRegistry(const [
        ToolDefinition(
          name: 'device_time',
          description: 'prueba',
          risk: RiskLevel.forbidden,
        ),
      ]),
    );

    frames.add(const UserMessage(id: 'm1', text: '¿Qué hora es?').encode());
    await pumpEventQueue();

    expect(sent.whereType<ToolRequest>(), isEmpty);
    expect(toolBlock(provider.requests.last)['is_error'], isTrue);
    expect(sent.whereType<AssistantDone>(), hasLength(1));
    await frames.close();
  });

  test('si el teléfono no responde, el modelo recibe el error', () async {
    start(deviceTools, timeout: const Duration(milliseconds: 20));

    frames.add(const UserMessage(id: 'm1', text: '¿Qué hora es?').encode());
    await Future<void>.delayed(const Duration(milliseconds: 60));
    await pumpEventQueue();

    expect(toolBlock(provider.requests.last)['is_error'], isTrue);
    expect(sent.whereType<AssistantDone>(), hasLength(1));
    await frames.close();
  });

  Stream<ModelEvent> internalLoop(
    ModelRequest request,
    List<ToolOutcome> outcomes, {
    int calls = 1,
  }) async* {
    for (var i = 0; i < calls; i++) {
      outcomes.add(await request.runTool!('device_time', const {}));
    }
    yield* answer('Listo, señor.');
  }

  test(
    'el proveedor con bucle propio usa la misma política y el teléfono',
    () async {
      final outcomes = <ToolOutcome>[];
      provider = ScriptedProvider((request) => internalLoop(request, outcomes));
      final session = start(deviceTools);

      frames.add(const UserMessage(id: 'm1', text: '¿Qué hora es?').encode());
      await pumpEventQueue();
      final request = sent.whereType<ToolRequest>().single;
      frames.add(
        ToolResult(callId: request.callId, output: {'hora': '10:00'}).encode(),
      );
      await pumpEventQueue();

      expect(outcomes.single.isError, isFalse);
      expect(jsonDecode(outcomes.single.content), {'hora': '10:00'});
      expect(sent.whereType<AssistantDone>().single.text, 'Listo, señor.');
      expect(session.history, hasLength(2));
      await frames.close();
    },
  );

  test('el proveedor con bucle propio no se salta la política', () async {
    final outcomes = <ToolOutcome>[];
    provider = ScriptedProvider((request) => internalLoop(request, outcomes));
    start(
      ToolRegistry(const [
        ToolDefinition(
          name: 'device_time',
          description: 'prueba',
          risk: RiskLevel.critical,
        ),
      ]),
    );

    frames.add(const UserMessage(id: 'm1', text: '¿Qué hora es?').encode());
    await pumpEventQueue();
    final confirm = sent.whereType<ConfirmRequest>().single;
    expect(confirm.level, ApprovalLevel.strong);
    frames.add(
      ConfirmResponse(
        confirmId: confirm.confirmId,
        approved: true,
        method: ApprovalMethod.voice,
      ).encode(),
    );
    await pumpEventQueue();

    expect(sent.whereType<ToolRequest>(), isEmpty);
    expect(outcomes.single.isError, isTrue);
    await frames.close();
  });

  test('corta las herramientas al pasar el límite por respuesta', () async {
    final outcomes = <ToolOutcome>[];
    provider = ScriptedProvider(
      (request) => internalLoop(request, outcomes, calls: 21),
    );
    start(deviceTools, timeout: const Duration(milliseconds: 5));

    frames.add(const UserMessage(id: 'm1', text: '¿Qué hora es?').encode());
    await Future<void>.delayed(const Duration(milliseconds: 200));
    await pumpEventQueue();

    expect(sent.whereType<ToolRequest>(), hasLength(20));
    expect(outcomes.last.content, contains('límite'));
    await frames.close();
  });

  group('herramientas del Brain', () {
    const status = ToolDefinition(
      name: 'spotify_status',
      description: 'Estado de Spotify.',
      risk: RiskLevel.free,
    );

    late StreamController<Object?> local;
    late List<ServerMessage> localSent;
    late ScriptedProvider localProvider;

    Future<void> start(ServerToolHandler handler) async {
      local = StreamController<Object?>();
      localSent = [];
      localProvider = ScriptedProvider((request) {
        if (request.messages.length == 1) {
          return Stream.value(TurnCompleted(toolTurn('spotify_status')));
        }
        return answer('Listo, señor.');
      });
      final session = ConversationSession(
        provider: localProvider,
        system: 'sistema',
        deviceName: 'Galaxy A53',
        send: (String frame) => localSent.add(ServerMessage.decode(frame)),
        tools: ToolRegistry([...deviceTools.all, status]),
        serverTools: {'spotify_status': handler},
        log: StringBuffer(),
      );
      unawaited(session.run(local.stream));
      local.add(const UserMessage(id: 'm1', text: '¿Qué suena?').encode());
      await pumpEventQueue();
    }

    Future<Map<String, Object?>> finish() async {
      await pumpEventQueue();
      expect(localSent.whereType<AssistantDone>().single.text, 'Listo, señor.');
      await local.close();
      return toolBlock(localProvider.requests.last);
    }

    test('se ejecutan en el Brain sin pedirle nada al teléfono', () async {
      await start((input, context) async => {'sonando': true});

      expect(localSent.whereType<ToolRequest>(), isEmpty);
      final block = await finish();
      expect(jsonDecode(block['content']! as String), {'sonando': true});
      expect(block, isNot(contains('is_error')));
    });

    test('sus errores llegan al modelo como explicación', () async {
      await start(
        (input, context) async =>
            throw const ServerToolException('Spotify no vinculado'),
      );

      final block = await finish();
      expect(block['content'], 'Spotify no vinculado');
      expect(block['is_error'], isTrue);
    });

    test('pueden pedirle al teléfono una acción libre', () async {
      await start((input, context) async {
        final opened = await context.call('app_open', {'nombre': 'Spotify'});
        return {'abierta': opened['abierta']};
      });

      final request = localSent.whereType<ToolRequest>().single;
      expect(request.name, 'app_open');
      expect(request.input, {'nombre': 'Spotify'});
      local.add(
        ToolResult(callId: request.callId, output: {'abierta': true}).encode(),
      );

      final block = await finish();
      expect(jsonDecode(block['content']! as String), {'abierta': true});
    });

    test(
      'nunca pueden usar por su cuenta una acción con confirmación',
      () async {
        await start((input, context) async {
          await context.call('whatsapp_send', {
            'contacto': 'Ana',
            'texto': 'Hola',
          });
          return {'enviado': true};
        });

        expect(localSent.whereType<ToolRequest>(), isEmpty);
        expect(localSent.whereType<ConfirmRequest>(), isEmpty);
        final block = await finish();
        expect(block['is_error'], isTrue);
        expect(block['content'], contains('whatsapp_send'));
      },
    );

    test(
      'pueden usar otra herramienta del Brain y saber qué se confirma',
      () async {
        final calls = <String>[];
        final local = StreamController<Object?>();
        final localSent = <ServerMessage>[];
        final localProvider = ScriptedProvider((request) {
          if (request.messages.length == 1) {
            return Stream.value(TurnCompleted(toolTurn('spotify_status')));
          }
          return answer('Listo, señor.');
        });
        const other = ToolDefinition(
          name: 'spotify_like',
          description: 'Me gusta.',
          risk: RiskLevel.free,
        );
        final session = ConversationSession(
          provider: localProvider,
          system: 'sistema',
          deviceName: 'Galaxy A53',
          send: (String frame) => localSent.add(ServerMessage.decode(frame)),
          tools: ToolRegistry([...deviceTools.all, status, other]),
          serverTools: {
            'spotify_status': (input, context) async {
              final liked = await context.call('spotify_like', const {});
              return {
                'liked': liked['ok'],
                'confirma': context.needsApproval('sms_send', const {}),
                'libre': context.needsApproval('flashlight_set', const {}),
              };
            },
            'spotify_like': (input, context) async {
              calls.add('like');
              return {'ok': true};
            },
          },
          log: StringBuffer(),
        );
        unawaited(session.run(local.stream));
        local.add(const UserMessage(id: 'm1', text: 'Guárdala').encode());
        await pumpEventQueue();

        expect(calls, ['like']);
        expect(localSent.whereType<ToolRequest>(), isEmpty);
        final block = toolBlock(localProvider.requests.last);
        expect(jsonDecode(block['content']! as String), {
          'liked': true,
          'confirma': true,
          'libre': false,
        });
        await local.close();
      },
    );
  });
}

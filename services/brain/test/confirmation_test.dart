import 'dart:async';

import 'package:jarvis_brain/jarvis_brain.dart';
import 'package:jarvis_protocol/jarvis_protocol.dart';
import 'package:test/test.dart';

import 'support/scripted_provider.dart';

const reply = ToolDefinition(
  name: 'notifications_reply',
  description: 'prueba',
  risk: RiskLevel.confirm,
);

const wipe = ToolDefinition(
  name: 'wipe',
  description: 'prueba',
  risk: RiskLevel.critical,
);

ModelTurn toolTurn(String name) {
  return ModelTurn(
    provider: 'guion',
    model: 'modelo-de-prueba',
    content: [
      {
        'type': 'tool_use',
        'id': 'toolu_1',
        'name': name,
        'input': {'id': 'n1', 'texto': 'llego en 10'},
      },
    ],
    stopReason: 'tool_use',
    usage: const ModelUsage(),
  );
}

void main() {
  late StreamController<Object?> frames;
  late List<ServerMessage> sent;
  late ScriptedProvider provider;
  late DateTime now;
  late String toolName;

  void start(List<ToolDefinition> tools, {Duration? confirmTimeout}) {
    frames = StreamController<Object?>();
    sent = [];
    final session = ConversationSession(
      provider: provider,
      system: 'sistema',
      deviceName: 'Galaxy A53',
      send: (String frame) => sent.add(ServerMessage.decode(frame)),
      tools: ToolRegistry(tools),
      confirmTimeout: confirmTimeout ?? const Duration(seconds: 5),
      clock: () => now,
      log: StringBuffer(),
    );
    unawaited(session.run(frames.stream));
  }

  Map<String, Object?> lastToolBlock() {
    final content = provider.requests.last.messages.last['content']!;
    return (content as List<Object?>).single! as Map<String, Object?>;
  }

  Future<ConfirmRequest> ask(String id) async {
    frames.add(UserMessage(id: id, text: 'Hazlo').encode());
    await pumpEventQueue();
    return sent.whereType<ConfirmRequest>().last;
  }

  Future<void> respond(
    ConfirmRequest request, {
    bool approved = true,
    ApprovalMethod? method = ApprovalMethod.button,
  }) async {
    frames.add(
      ConfirmResponse(
        confirmId: request.confirmId,
        approved: approved,
        method: method,
      ).encode(),
    );
    await pumpEventQueue();
  }

  Future<void> runTool() async {
    final request = sent.whereType<ToolRequest>().last;
    frames.add(
      ToolResult(callId: request.callId, output: {'enviado': true}).encode(),
    );
    await pumpEventQueue();
  }

  setUp(() {
    now = DateTime(2026, 12, 27, 12);
    toolName = reply.name;
    provider = ScriptedProvider((request) {
      final last = request.messages.last['content'];
      if (last is String) {
        return Stream.value(TurnCompleted(toolTurn(toolName)));
      }
      return answer('Listo, señor.');
    });
  });

  test('pide confirmación antes de tocar el teléfono', () async {
    start([reply]);

    final request = await ask('m1');

    expect(request.level, ApprovalLevel.confirm);
    expect(request.replyTo, 'm1');
    expect(request.input, {'id': 'n1', 'texto': 'llego en 10'});
    expect(sent.whereType<ToolRequest>(), isEmpty);

    await respond(request);
    await runTool();

    expect(sent.whereType<ToolRequest>(), hasLength(1));
    expect(lastToolBlock()['is_error'], isNull);
    expect(sent.whereType<AssistantDone>().single.text, 'Listo, señor.');
    await frames.close();
  });

  test(
    'si el usuario dice que no, el teléfono nunca recibe la acción',
    () async {
      start([reply]);

      await respond(await ask('m1'), approved: false);

      expect(sent.whereType<ToolRequest>(), isEmpty);
      expect(lastToolBlock()['is_error'], isTrue);
      expect(lastToolBlock()['content'], contains('no autorizó'));
      await frames.close();
    },
  );

  test('con una voz desconocida no basta un sí de palabra', () async {
    start([reply]);

    frames.add(
      const UserMessage(
        id: 'm1',
        text: 'Hazlo',
        voice: VoiceCheck(owner: false, score: 0.12),
      ).encode(),
    );
    await pumpEventQueue();
    await respond(
      sent.whereType<ConfirmRequest>().last,
      method: ApprovalMethod.voice,
    );

    expect(sent.whereType<ToolRequest>(), isEmpty);
    expect(lastToolBlock()['is_error'], isTrue);
    expect(lastToolBlock()['content'], contains('no es la del dueño'));
    await frames.close();
  });

  test('con una voz desconocida el botón sigue sirviendo', () async {
    start([reply]);

    frames.add(
      const UserMessage(
        id: 'm1',
        text: 'Hazlo',
        voice: VoiceCheck(owner: false, score: 0.12),
      ).encode(),
    );
    await pumpEventQueue();
    await respond(sent.whereType<ConfirmRequest>().last);

    expect(sent.whereType<ToolRequest>(), hasLength(1));
    await frames.close();
  });

  test('con la voz del dueño un sí de palabra aprueba', () async {
    start([reply]);

    frames.add(
      const UserMessage(
        id: 'm1',
        text: 'Hazlo',
        voice: VoiceCheck(owner: true, score: 0.81),
      ).encode(),
    );
    await pumpEventQueue();
    await respond(
      sent.whereType<ConfirmRequest>().last,
      method: ApprovalMethod.voice,
    );

    expect(sent.whereType<ToolRequest>(), hasLength(1));
    await frames.close();
  });

  test('sin respuesta a tiempo se rechaza', () async {
    start([reply], confirmTimeout: const Duration(milliseconds: 20));

    frames.add(const UserMessage(id: 'm1', text: 'Hazlo').encode());
    await Future<void>.delayed(const Duration(milliseconds: 60));
    await pumpEventQueue();

    expect(sent.whereType<ToolRequest>(), isEmpty);
    expect(lastToolBlock()['content'], contains('no respondió'));
    await frames.close();
  });

  test('lo crítico exige huella y luego confía unos minutos', () async {
    toolName = wipe.name;
    start([wipe]);

    final first = await ask('m1');
    expect(first.level, ApprovalLevel.strong);
    await respond(first, method: ApprovalMethod.biometric);
    await runTool();

    now = now.add(const Duration(minutes: 2));
    final second = await ask('m2');
    expect(second.level, ApprovalLevel.confirm);
    await respond(second, method: ApprovalMethod.voice);
    await runTool();

    now = now.add(const Duration(minutes: 10));
    final third = await ask('m3');
    expect(third.level, ApprovalLevel.strong);
    await frames.close();
  });

  test('cancelar durante la confirmación no ejecuta nada', () async {
    start([reply]);

    final request = await ask('m1');
    frames.add(const CancelReply(replyTo: 'm1').encode());
    await pumpEventQueue();
    await respond(request);

    expect(sent.whereType<ToolRequest>(), isEmpty);
    expect(sent.whereType<ServerError>().single.code, ErrorCodes.cancelled);
    await frames.close();
  });

  group('motor de políticas', () {
    const engine = PolicyEngine();
    final trust = TrustContext(now: DateTime(2026, 12, 27));

    test('confirmar acepta botón o voz, pero no un sí sin método', () {
      expect(
        engine.accepts(
          ApprovalLevel.confirm,
          const ConfirmResponse(confirmId: 'k', approved: true),
        ),
        isFalse,
      );
      expect(
        engine.accepts(
          ApprovalLevel.confirm,
          const ConfirmResponse(
            confirmId: 'k',
            approved: true,
            method: ApprovalMethod.voice,
          ),
        ),
        isTrue,
      );
    });

    test('una voz desconocida reciente invalida el sí de palabra', () {
      const voice = ConfirmResponse(
        confirmId: 'k',
        approved: true,
        method: ApprovalMethod.voice,
      );
      const button = ConfirmResponse(
        confirmId: 'k',
        approved: true,
        method: ApprovalMethod.button,
      );
      final checkedAt = DateTime(2026, 12, 30, 12);
      TrustContext at(DateTime now, {bool owner = false}) => TrustContext(
        now: now,
        voice: VoiceCheck(owner: owner, score: owner ? 0.8 : 0.1),
        voiceAt: checkedAt,
      );
      final soon = checkedAt.add(const Duration(minutes: 1));
      final later = checkedAt.add(const Duration(minutes: 6));

      expect(engine.accepts(ApprovalLevel.confirm, voice, at(soon)), isFalse);
      expect(engine.accepts(ApprovalLevel.confirm, button, at(soon)), isTrue);
      expect(engine.accepts(ApprovalLevel.confirm, voice, at(later)), isTrue);
      expect(
        engine.accepts(ApprovalLevel.confirm, voice, at(soon, owner: true)),
        isTrue,
      );
      expect(engine.accepts(ApprovalLevel.confirm, voice, trust), isTrue);
    });

    test('lo fuerte solo acepta la huella', () {
      for (final method in ApprovalMethod.values) {
        expect(
          engine.accepts(
            ApprovalLevel.strong,
            ConfirmResponse(confirmId: 'k', approved: true, method: method),
          ),
          method == ApprovalMethod.biometric,
          reason: method.name,
        );
      }
    });

    test('cada riesgo tiene su decisión', () {
      expect(engine.decide(null, trust), isA<Deny>());
      expect(engine.decide(deviceTools['device_time'], trust), isA<Allow>());
      expect(
        engine.decide(reply, trust),
        isA<NeedsApproval>().having(
          (d) => d.level,
          'level',
          ApprovalLevel.confirm,
        ),
      );
    });
  });
}

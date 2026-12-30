import 'package:jarvis_protocol/jarvis_protocol.dart';
import 'package:test/test.dart';

void main() {
  test('los mensajes del cliente sobreviven a codificar y decodificar', () {
    final decoded = ClientMessage.decode(
      const UserMessage(id: 'm1', text: 'Hola, Jarvis').encode(),
    );

    expect(
      decoded,
      isA<UserMessage>()
          .having((m) => m.id, 'id', 'm1')
          .having((m) => m.text, 'text', 'Hola, Jarvis'),
    );
    expect(
      ClientMessage.decode(const CancelReply(replyTo: 'm1').encode()),
      isA<CancelReply>().having((m) => m.replyTo, 'replyTo', 'm1'),
    );
  });

  test('los mensajes del servidor sobreviven a codificar y decodificar', () {
    final messages = <ServerMessage>[
      const SessionReady(sessionId: 's1', deviceName: 'Galaxy A53'),
      const AssistantDelta(replyTo: 'm1', text: 'Buenas'),
      const AssistantDone(
        replyTo: 'm1',
        text: 'Buenas tardes',
        provider: 'anthropic-api',
        model: 'claude-opus-5-5',
      ),
      const ServerError(code: ErrorCodes.busy, message: 'Ocupado'),
      const ConfirmRequest(
        confirmId: 'k1',
        replyTo: 'm1',
        name: 'notifications_reply',
        input: {'texto': 'llego en 10'},
        level: ApprovalLevel.confirm,
        summary: 'Responder «llego en 10»',
      ),
      const ToolRequest(
        callId: 'c1',
        replyTo: 'm1',
        name: 'device_time',
        input: {'formato': 'corto'},
      ),
    ];

    for (final message in messages) {
      final decoded = ServerMessage.decode(message.encode());
      expect(decoded.runtimeType, message.runtimeType);
      expect(decoded.toJson(), message.toJson());
    }
  });

  test('el resultado de una herramienta distingue éxito y error', () {
    final ok = ClientMessage.decode(
      const ToolResult(callId: 'c1', output: {'hora': '10:00'}).encode(),
    );
    final failed = ClientMessage.decode(
      const ToolResult(callId: 'c2', error: 'sin permiso').encode(),
    );

    expect(
      ok,
      isA<ToolResult>().having((m) => m.ok, 'ok', isTrue).having(
        (m) => m.output,
        'output',
        {'hora': '10:00'},
      ),
    );
    expect(
      failed,
      isA<ToolResult>()
          .having((m) => m.ok, 'ok', isFalse)
          .having((m) => m.error, 'error', 'sin permiso'),
    );
  });

  test('la confirmación viaja con su nivel y su método', () {
    final approved = ClientMessage.decode(
      const ConfirmResponse(
        confirmId: 'k1',
        approved: true,
        method: ApprovalMethod.biometric,
      ).encode(),
    );
    final rejected = ClientMessage.decode(
      '{"type":"confirm_response","confirmId":"k2"}',
    );

    expect(
      approved,
      isA<ConfirmResponse>()
          .having((m) => m.approved, 'approved', isTrue)
          .having((m) => m.method, 'method', ApprovalMethod.biometric),
    );
    expect(
      rejected,
      isA<ConfirmResponse>()
          .having((m) => m.approved, 'approved', isFalse)
          .having((m) => m.method, 'method', isNull),
    );
    expect(
      () => ClientMessage.decode(
        '{"type":"confirm_response","confirmId":"k3","approved":true,'
        '"method":"huella"}',
      ),
      throwsA(isA<ProtocolException>()),
    );
  });

  test('rechaza JSON inválido, tipos desconocidos y campos faltantes', () {
    expect(
      () => ClientMessage.decode('no es json'),
      throwsA(isA<ProtocolException>()),
    );
    expect(
      () => ClientMessage.decode('[1, 2]'),
      throwsA(isA<ProtocolException>()),
    );
    expect(
      () => ClientMessage.decode('{"type": "borrar_todo"}'),
      throwsA(isA<ProtocolException>()),
    );
    expect(
      () => ClientMessage.decode('{"type": "user_message", "id": "m1"}'),
      throwsA(isA<ProtocolException>()),
    );
  });

  test('el mensaje lleva la verificación de voz si la hay', () {
    final decoded = ClientMessage.decode(
      const UserMessage(
        id: 'm2',
        text: 'Apaga el wifi',
        voice: VoiceCheck(owner: true, score: 0.71),
      ).encode(),
    );
    expect(
      decoded,
      isA<UserMessage>()
          .having((m) => m.voice?.owner, 'owner', isTrue)
          .having((m) => m.voice?.score, 'score', 0.71),
    );
    expect(
      (ClientMessage.decode(
        const UserMessage(id: 'm3', text: 'Hola').encode(),
      ) as UserMessage).voice,
      isNull,
    );
    expect(
      const UserMessage(id: 'm3', text: 'Hola').toJson().containsKey('voice'),
      isFalse,
    );
  });

  test('rechaza una verificación de voz mal formada', () {
    expect(
      () => ClientMessage.decode(
        '{"type": "user_message", "id": "m1", "text": "Hola", '
        '"voice": {"owner": "sí", "score": 0.5}}',
      ),
      throwsA(isA<ProtocolException>()),
    );
  });
}

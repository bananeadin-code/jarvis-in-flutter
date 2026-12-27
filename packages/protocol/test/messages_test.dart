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
}

import 'dart:async';

import 'package:jarvis_brain/jarvis_brain.dart';
import 'package:jarvis_protocol/jarvis_protocol.dart';
import 'package:test/test.dart';

import 'support/scripted_provider.dart';

class Harness {
  Harness(this.provider) {
    session = ConversationSession(
      provider: provider,
      system: 'sistema',
      deviceName: 'Galaxy A53',
      id: 's1',
      send: (String frame) => sent.add(ServerMessage.decode(frame)),
      log: StringBuffer(),
    );
    running = session.run(frames.stream);
  }

  final ScriptedProvider provider;
  final frames = StreamController<Object?>();
  final sent = <ServerMessage>[];
  late final ConversationSession session;
  late final Future<void> running;

  Future<void> send(ClientMessage message) async {
    frames.add(message.encode());
    await pumpEventQueue();
  }

  Future<void> close() async {
    await frames.close();
    await running;
  }

  List<ServerError> get errors => sent.whereType<ServerError>().toList();
}

void main() {
  test('saluda, transmite la respuesta y conserva el historial', () async {
    final harness = Harness(ScriptedProvider((_) => answer('Buenas tardes')));

    await harness.send(const UserMessage(id: 'm1', text: 'Hola'));
    await harness.send(const UserMessage(id: 'm2', text: '¿Qué tal?'));
    await harness.close();

    expect(harness.sent.first, isA<SessionReady>());
    expect(harness.sent.whereType<AssistantDelta>().map((m) => m.replyTo), [
      'm1',
      'm2',
    ]);
    final done = harness.sent.whereType<AssistantDone>().first;
    expect(done.text, 'Buenas tardes');
    expect(done.provider, 'guion');
    expect(harness.provider.requests.last.messages, hasLength(3));
    expect(harness.session.history, hasLength(4));
  });

  test(
    'responde con un error a un mensaje inválido y sigue funcionando',
    () async {
      final harness = Harness(ScriptedProvider((_) => answer('Aquí sigo')));

      harness.frames.add('esto no es json');
      await pumpEventQueue();
      await harness.send(const UserMessage(id: 'm1', text: 'Hola'));
      await harness.close();

      expect(harness.errors.single.code, ErrorCodes.invalidMessage);
      expect(harness.sent.whereType<AssistantDone>(), hasLength(1));
    },
  );

  test('rechaza un mensaje mientras todavía responde', () async {
    final pending = StreamController<ModelEvent>();
    final harness = Harness(ScriptedProvider((_) => pending.stream));

    await harness.send(const UserMessage(id: 'm1', text: 'Hola'));
    await harness.send(const UserMessage(id: 'm2', text: 'Otra cosa'));

    expect(harness.errors.single.code, ErrorCodes.busy);
    expect(harness.errors.single.replyTo, 'm2');
    await harness.close();
  });

  test('cancela una respuesta en curso y la quita del historial', () async {
    var cancelled = false;
    final pending = StreamController<ModelEvent>(
      onCancel: () => cancelled = true,
    );
    final harness = Harness(ScriptedProvider((_) => pending.stream));

    await harness.send(
      const UserMessage(id: 'm1', text: 'Cuéntame algo largo'),
    );
    pending.add(const TextDelta('Había una vez'));
    await pumpEventQueue();
    await harness.send(const CancelReply(replyTo: 'm1'));

    expect(cancelled, isTrue);
    expect(harness.errors.single.code, ErrorCodes.cancelled);
    expect(harness.session.history, isEmpty);
    await harness.close();
  });

  test('informa si el modelo falla y deja el historial limpio', () async {
    final harness = Harness(
      ScriptedProvider((_) => Stream.error(Exception('sin conexión'))),
    );

    await harness.send(const UserMessage(id: 'm1', text: 'Hola'));
    await harness.close();

    expect(harness.errors.single.code, ErrorCodes.modelUnavailable);
    expect(harness.session.history, isEmpty);
  });

  test('informa un rechazo del modelo sin guardarlo en el historial', () async {
    final harness = Harness(
      ScriptedProvider(
        (_) => Stream.value(TurnCompleted(textTurn('', stopReason: 'refusal'))),
      ),
    );

    await harness.send(const UserMessage(id: 'm1', text: 'Algo prohibido'));
    await harness.close();

    expect(harness.errors.single.code, ErrorCodes.refused);
    expect(harness.session.history, isEmpty);
  });

  test('rechaza mensajes demasiado largos', () async {
    final harness = Harness(ScriptedProvider((_) => answer('no debería')));

    await harness.send(UserMessage(id: 'm1', text: 'a' * 5000));
    await harness.close();

    expect(harness.errors.single.code, ErrorCodes.messageTooLong);
    expect(harness.provider.requests, isEmpty);
  });
}

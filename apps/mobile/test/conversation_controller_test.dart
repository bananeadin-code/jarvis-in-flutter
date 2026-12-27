import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jarvis_in_flutter/core/credentials.dart';
import 'package:jarvis_in_flutter/features/conversation/brain_link.dart';
import 'package:jarvis_in_flutter/features/conversation/conversation_controller.dart';
import 'package:jarvis_in_flutter/features/pairing/credentials_controller.dart';
import 'package:jarvis_protocol/jarvis_protocol.dart';

import 'support/fakes.dart';

void main() {
  late FakeBrainLink link;
  late InMemoryCredentialsStore store;
  late ProviderContainer container;

  setUp(() async {
    link = FakeBrainLink();
    store = InMemoryCredentialsStore(testCredentials);
    container = ProviderContainer(
      overrides: [
        credentialsStoreProvider.overrideWithValue(store),
        brainLinkFactoryProvider.overrideWithValue((_) => link),
      ],
    );
    addTearDown(container.dispose);
    await container.read(credentialsProvider.future);
    container.listen(conversationProvider, (_, _) {});
  });

  ConversationState state() => container.read(conversationProvider);
  ConversationController controller() =>
      container.read(conversationProvider.notifier);

  test('se conecta y queda en línea al recibir la sesión', () {
    expect(link.started, isTrue);
    expect(state().status, LinkStatus.connecting);

    link.ready();

    expect(state().status, LinkStatus.online);
    expect(state().canSend, isTrue);
  });

  test('envía un mensaje y arma la respuesta en streaming', () {
    link.ready();

    controller().send('  Hola, Jarvis  ');

    final sent = link.sent.single as UserMessage;
    expect(sent.text, 'Hola, Jarvis');
    expect(state().pendingId, sent.id);
    expect(state().canSend, isFalse);

    link.reply(AssistantDelta(replyTo: sent.id, text: 'Buenas '));
    link.reply(AssistantDelta(replyTo: sent.id, text: 'tardes'));
    expect(state().entries.last.text, 'Buenas tardes');
    expect(state().entries.last.streaming, isTrue);

    link.reply(
      AssistantDone(
        replyTo: sent.id,
        text: 'Buenas tardes, señor.',
        provider: 'claude-code',
        model: 'claude-opus-5-5',
      ),
    );
    expect(state().entries.last.text, 'Buenas tardes, señor.');
    expect(state().entries.last.streaming, isFalse);
    expect(state().pendingId, isNull);
    expect(state().entries, hasLength(2));
  });

  test('cancela la respuesta en curso', () {
    link.ready();
    controller().send('Cuéntame algo largo');
    final id = (link.sent.single as UserMessage).id;
    link.reply(AssistantDelta(replyTo: id, text: 'Había una vez'));

    controller().cancel();
    expect(link.sent.last, isA<CancelReply>());

    link.reply(
      ServerError(
        replyTo: id,
        code: ErrorCodes.cancelled,
        message: 'Respuesta cancelada',
      ),
    );
    expect(state().pendingId, isNull);
    expect(state().entries.last.streaming, isFalse);
    expect(state().entries.where((e) => e.speaker == Speaker.notice), isEmpty);
  });

  test('muestra un aviso ante un error del Brain', () {
    link.ready();
    controller().send('Hola');
    final id = (link.sent.single as UserMessage).id;

    link.reply(
      ServerError(
        replyTo: id,
        code: ErrorCodes.modelUnavailable,
        message: 'sin modelo',
      ),
    );

    expect(state().entries.last.speaker, Speaker.notice);
    expect(
      state().entries.last.text,
      describeError(ErrorCodes.modelUnavailable),
    );
  });

  test('avisa si la conexión se pierde a mitad de una respuesta', () {
    link.ready();
    controller().send('Hola');

    link.emit(const LinkDown(Duration(seconds: 1)));

    expect(state().status, LinkStatus.offline);
    expect(state().pendingId, isNull);
    expect(state().entries.last.speaker, Speaker.notice);
  });

  test('olvida las credenciales si el Brain revocó el dispositivo', () async {
    link.emit(const LinkUnauthorized());
    await Future<void>.delayed(Duration.zero);

    expect(store.saved, isNull);
    expect(container.read(credentialsProvider).value, isNull);
  });

  test(
    'ejecuta la herramienta que pide el Brain y devuelve el resultado',
    () async {
      link.ready();

      link.reply(
        const ToolRequest(
          callId: 'c1',
          replyTo: 'm1',
          name: 'device_time',
          input: {},
        ),
      );
      await pumpEventQueue();

      final result = link.sent.whereType<ToolResult>().single;
      expect(result.callId, 'c1');
      expect(result.ok, isTrue);
      expect(result.output, contains('fechaHora'));
    },
  );

  test('rechaza una herramienta que el teléfono no tiene', () async {
    link.ready();

    link.reply(
      const ToolRequest(
        callId: 'c2',
        replyTo: 'm1',
        name: 'borrar_todo',
        input: {},
      ),
    );
    await pumpEventQueue();

    expect(link.sent.whereType<ToolResult>().single.ok, isFalse);
  });

  test('no envía si no hay conexión', () {
    controller().send('Hola');

    expect(link.sent, isEmpty);
    expect(state().entries, isEmpty);
  });
}

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jarvis_in_flutter/core/credentials.dart';
import 'package:jarvis_in_flutter/features/confirmation/confirmation.dart';
import 'package:jarvis_in_flutter/features/conversation/brain_link.dart';
import 'package:jarvis_in_flutter/features/conversation/conversation_controller.dart';
import 'package:jarvis_in_flutter/features/pairing/credentials_controller.dart';
import 'package:jarvis_in_flutter/features/voice/speaker_api.g.dart';
import 'package:jarvis_in_flutter/features/voice/speaker_verification.dart';
import 'package:jarvis_in_flutter/features/voice/voice_enrollment.dart';
import 'package:jarvis_protocol/jarvis_protocol.dart';

import 'support/fakes.dart';

class FakeSpeakerApi extends Fake implements SpeakerHostApi {
  @override
  Future<VoiceCheckResult?> verifyWake() async =>
      VoiceCheckResult(owner: false, score: 0.2);
}

class FakeAuthenticator implements Authenticator {
  var result = true;
  final reasons = <String>[];

  @override
  Future<bool> authenticate(String reason) async {
    reasons.add(reason);
    return result;
  }
}

ConfirmRequest confirmFor(String replyTo, {ApprovalLevel? level}) {
  return ConfirmRequest(
    confirmId: 'k1',
    replyTo: replyTo,
    name: 'algo',
    input: const {},
    level: level ?? ApprovalLevel.confirm,
    summary: 'Enviar «hola»',
  );
}

void main() {
  late FakeBrainLink link;
  late FakeAuthenticator authenticator;
  late InMemoryCredentialsStore store;
  late ProviderContainer container;

  setUp(() async {
    link = FakeBrainLink();
    authenticator = FakeAuthenticator();
    store = InMemoryCredentialsStore(testCredentials);
    container = ProviderContainer(
      overrides: [
        credentialsStoreProvider.overrideWithValue(store),
        brainLinkFactoryProvider.overrideWithValue((_) => link),
        authenticatorProvider.overrideWithValue(authenticator),
        speakerApiProvider.overrideWithValue(FakeSpeakerApi()),
      ],
    );
    addTearDown(container.dispose);
    await container.read(credentialsProvider.future);
    container.listen(conversationProvider, (_, _) {});
  });

  ConversationState state() => container.read(conversationProvider);
  ConversationController controller() =>
      container.read(conversationProvider.notifier);

  Future<String> askConfirmation({ApprovalLevel? level}) async {
    link.ready();
    controller().send('Respóndele a Ana');
    final id = (link.sent.single as UserMessage).id;
    link.reply(confirmFor(id, level: level));
    await pumpEventQueue();
    return id;
  }

  test('se conecta y queda en línea al recibir la sesión', () {
    expect(link.started, isTrue);
    expect(state().status, LinkStatus.connecting);

    link.ready();

    expect(state().status, LinkStatus.online);
    expect(state().canSend, isTrue);
  });

  test('adjunta la verificación de voz solo al siguiente mensaje', () async {
    await container.read(speakerVerificationProvider.notifier).verifyWake();
    link.ready();

    controller().send('Apaga el wifi');

    final sent = link.sent.single as UserMessage;
    expect(sent.voice?.owner, isFalse);
    expect(sent.voice?.score, 0.2);
    expect(container.read(speakerVerificationProvider), isNull);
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

  test('muestra la confirmación y la aprueba con el botón', () async {
    await askConfirmation();

    expect(state().confirmation?.text, 'Enviar «hola»');

    await controller().approve(ApprovalMethod.button);

    final response = link.sent.last as ConfirmResponse;
    expect(response.approved, isTrue);
    expect(response.method, ApprovalMethod.button);
    expect(state().confirmation, isNull);
  });

  test('un sí dicho responde la confirmación sin enviar un mensaje', () async {
    await askConfirmation();

    controller().send('Sí, envíalo');
    await pumpEventQueue();

    expect(link.sent.whereType<UserMessage>(), hasLength(1));
    final response = link.sent.last as ConfirmResponse;
    expect(response.approved, isTrue);
    expect(response.method, ApprovalMethod.voice);
  });

  test('si no entiende la respuesta pregunta una vez más', () async {
    await askConfirmation();

    controller().send('mmm, cambia el texto');

    expect(link.sent.whereType<ConfirmResponse>(), isEmpty);
    expect(state().confirmation?.attempt, 1);

    controller().send('sí, adelante');
    await pumpEventQueue();

    expect((link.sent.last as ConfirmResponse).approved, isTrue);
  });

  test('a la segunda respuesta dudosa cancela', () async {
    await askConfirmation();

    controller().send('mmm');
    controller().send('sí pero cambia el texto');

    final response = link.sent.last as ConfirmResponse;
    expect(response.approved, isFalse);
    expect(state().entries.last.text, 'Acción cancelada.');
  });

  test('un no claro cancela a la primera', () async {
    await askConfirmation();

    controller().send('no, gracias');

    expect((link.sent.last as ConfirmResponse).approved, isFalse);
  });

  test('lo crítico pide la huella aunque digas que sí', () async {
    await askConfirmation(level: ApprovalLevel.strong);

    controller().send('sí');
    await pumpEventQueue();

    expect(authenticator.reasons.single, contains('Enviar «hola»'));
    expect(
      (link.sent.last as ConfirmResponse).method,
      ApprovalMethod.biometric,
    );
  });

  test('si la huella falla, se rechaza', () async {
    await askConfirmation(level: ApprovalLevel.strong);
    authenticator.result = false;

    await controller().approve(ApprovalMethod.button);

    expect((link.sent.last as ConfirmResponse).approved, isFalse);
  });

  test('ignora una confirmación de otra respuesta', () async {
    link.ready();
    link.reply(confirmFor('vieja'));
    await pumpEventQueue();

    expect(state().confirmation, isNull);
    expect((link.sent.single as ConfirmResponse).approved, isFalse);
  });

  test('no envía si no hay conexión', () {
    controller().send('Hola');

    expect(link.sent, isEmpty);
    expect(state().entries, isEmpty);
  });
}

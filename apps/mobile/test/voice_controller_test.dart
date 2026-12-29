import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jarvis_in_flutter/core/credentials.dart';
import 'package:jarvis_in_flutter/features/conversation/brain_link.dart';
import 'package:jarvis_in_flutter/features/conversation/conversation_controller.dart';
import 'package:jarvis_in_flutter/features/pairing/credentials_controller.dart';
import 'package:jarvis_in_flutter/features/voice/dictation_settings.dart';
import 'package:jarvis_in_flutter/features/voice/speech_input.dart';
import 'package:jarvis_in_flutter/features/voice/speech_output.dart';
import 'package:jarvis_in_flutter/features/voice/voice_controller.dart';
import 'package:jarvis_protocol/jarvis_protocol.dart';

import 'support/fakes.dart';

const settings = DictationSettings(
  autoSendAfter: Duration(milliseconds: 60),
  giveUpAfter: Duration(milliseconds: 120),
  restartDelay: Duration(milliseconds: 5),
  retryDelay: Duration(milliseconds: 5),
);

Future<void> wait(int milliseconds) {
  return Future<void>.delayed(Duration(milliseconds: milliseconds));
}

void main() {
  late FakeBrainLink link;
  late FakeSpeechInput input;
  late FakeSpeechOutput output;
  late ProviderContainer container;

  Future<void> setUpWith({bool micAvailable = true}) async {
    link = FakeBrainLink();
    input = FakeSpeechInput(available: micAvailable);
    output = FakeSpeechOutput();
    container = ProviderContainer(
      overrides: [
        credentialsStoreProvider.overrideWithValue(
          InMemoryCredentialsStore(testCredentials),
        ),
        brainLinkFactoryProvider.overrideWithValue((_) => link),
        speechInputProvider.overrideWithValue(input),
        speechOutputProvider.overrideWithValue(output),
        dictationSettingsProvider.overrideWithValue(settings),
      ],
    );
    addTearDown(container.dispose);
    await container.read(credentialsProvider.future);
    container.listen(conversationProvider, (_, _) {});
    container.listen(voiceProvider, (_, _) {});
    link.ready();
  }

  VoiceState voice() => container.read(voiceProvider);
  VoiceController controller() => container.read(voiceProvider.notifier);
  List<UserMessage> sent() => link.sent.whereType<UserMessage>().toList();

  Future<void> say(String text) async {
    await controller().toggleListening();
    input.hear(text, isFinal: true);
    await controller().toggleListening();
  }

  test('junta los fragmentos aunque Android corte y envía al tocar', () async {
    await setUpWith();

    await controller().toggleListening();
    input.hear('prende la');
    input.hear('prende la luz', isFinal: true);
    input.cutByAndroid();
    await wait(20);

    expect(input.sessions, 2);
    expect(voice().phase, VoicePhase.listening);

    input.hear('de la sala', isFinal: true);
    expect(voice().transcript, 'prende la luz de la sala');
    expect(sent(), isEmpty);

    await controller().toggleListening();

    expect(sent().single.text, 'prende la luz de la sala');
    expect(voice().phase, VoicePhase.thinking);
  });

  test('envía solo tras un silencio largo', () async {
    await setUpWith();

    await controller().toggleListening();
    input.hear('hola, Jarvis', isFinal: true);
    await wait(30);
    expect(sent(), isEmpty);

    await wait(60);
    expect(sent().single.text, 'hola, Jarvis');
  });

  test('si no dices nada deja de escuchar sin enviar', () async {
    await setUpWith();

    await controller().toggleListening();
    await wait(160);

    expect(voice().phase, VoicePhase.idle);
    expect(sent(), isEmpty);
  });

  test('descartar no envía nada', () async {
    await setUpWith();

    await controller().toggleListening();
    input.hear('olvida esto');
    await controller().discardDictation();
    await wait(100);

    expect(voice().phase, VoicePhase.idle);
    expect(sent(), isEmpty);
  });

  test('editar devuelve el texto sin enviarlo', () async {
    await setUpWith();

    await controller().toggleListening();
    input.hear('red de tail scale', isFinal: true);
    final text = await controller().takeTranscript();

    expect(text, 'red de tail scale');
    expect(voice().phase, VoicePhase.idle);
    expect(sent(), isEmpty);
  });

  test('lee la respuesta frase por frase mientras llega', () async {
    await setUpWith();
    await say('hola');
    final id = sent().single.id;
    final speaking = Completer<void>();
    output.hold = speaking;

    link.reply(AssistantDelta(replyTo: id, text: 'Buenas tardes, señor. '));
    await pumpEventQueue();
    expect(output.spoken, ['Buenas tardes, señor.']);
    expect(voice().phase, VoicePhase.speaking);

    output.hold = null;
    speaking.complete();
    link.reply(AssistantDelta(replyTo: id, text: 'Todo en orden'));
    link.reply(
      AssistantDone(
        replyTo: id,
        text: 'Buenas tardes, señor. Todo en orden',
        provider: 'falso',
        model: 'falso',
      ),
    );
    await pumpEventQueue();

    expect(output.spoken, ['Buenas tardes, señor.', 'Todo en orden']);
    expect(voice().phase, VoicePhase.idle);
  });

  test('si hablas mientras Jarvis habla, se calla y cancela', () async {
    await setUpWith();
    await say('cuéntame algo');
    final id = sent().single.id;
    output.hold = Completer<void>();

    link.reply(AssistantDelta(replyTo: id, text: 'Había una vez. '));
    await pumpEventQueue();
    expect(voice().phase, VoicePhase.speaking);

    await controller().toggleListening();

    expect(output.stops, greaterThan(0));
    expect(link.sent.last, isA<CancelReply>());
    expect(voice().phase, VoicePhase.listening);

    link.reply(AssistantDelta(replyTo: id, text: 'Un rey. '));
    await pumpEventQueue();
    expect(output.spoken, ['Había una vez.']);
    await controller().discardDictation();
  });

  test('pregunta la confirmación en voz alta y escucha la respuesta', () async {
    await setUpWith();
    await say('respóndele a Ana');
    final id = sent().single.id;

    link.reply(
      ConfirmRequest(
        confirmId: 'k1',
        replyTo: id,
        name: 'algo',
        input: const {},
        level: ApprovalLevel.confirm,
        summary: 'Enviar «llego en 10»',
      ),
    );
    await pumpEventQueue();

    expect(output.spoken.last, 'Enviar «llego en 10». ¿Lo confirmas?');
    expect(voice().phase, VoicePhase.listening);

    input.hear('eh', isFinal: true);
    await controller().toggleListening();
    await pumpEventQueue();

    expect(
      output.spoken.last,
      'No te entendí. Enviar «llego en 10». ¿Lo confirmo, sí o no?',
    );
    expect(voice().phase, VoicePhase.listening);
    expect(link.sent.whereType<ConfirmResponse>(), isEmpty);

    input.hear('sí, adelante', isFinal: true);
    await controller().toggleListening();

    final response = link.sent.last as ConfirmResponse;
    expect(response.approved, isTrue);
    expect(link.sent.whereType<CancelReply>(), isEmpty);
  });

  test('con la voz silenciada solo muestra la respuesta', () async {
    await setUpWith();
    controller().toggleSpeakReplies();
    await say('hola');

    link.reply(
      AssistantDone(
        replyTo: sent().single.id,
        text: 'Buenas tardes.',
        provider: 'falso',
        model: 'falso',
      ),
    );
    await pumpEventQueue();

    expect(output.spoken, isEmpty);
    expect(voice().phase, VoicePhase.idle);
  });

  test('avisa si no hay acceso al micrófono', () async {
    await setUpWith(micAvailable: false);

    await controller().toggleListening();

    expect(voice().phase, VoicePhase.idle);
    expect(voice().error, isNotNull);
    expect(link.sent, isEmpty);
  });

  test('si Android falla vuelve a escuchar sin que se note', () async {
    await setUpWith();

    await controller().toggleListening();
    input.fail('server_disconnected');
    await wait(20);

    expect(input.sessions, 2);
    expect(voice().phase, VoicePhase.listening);
    expect(voice().error, isNull);

    input.hear('pon música', isFinal: true);
    await controller().toggleListening();
    expect(sent().single.text, 'pon música');
  });

  test('tras varios fallos seguidos lo deja y explica por qué', () async {
    await setUpWith();

    await controller().toggleListening();
    for (var attempt = 0; attempt < settings.maxFailures; attempt++) {
      input.fail('busy');
      await wait(20);
    }

    expect(voice().phase, VoicePhase.idle);
    expect(voice().error, contains('dejó de responder (busy)'));
    expect(sent(), isEmpty);
    expect(input.holdingAudio, isFalse);
  });

  test('si ya te había escuchado, envía lo dicho antes de rendirse', () async {
    await setUpWith();

    await controller().toggleListening();
    input.hear('llama a mamá', isFinal: true);
    for (var attempt = 0; attempt < settings.maxFailures; attempt++) {
      input.fail('client');
      await wait(20);
    }

    expect(sent().single.text, 'llama a mamá');
    expect(voice().error, isNotNull);
  });

  test(
    'pausa la música al escuchar y la devuelve cuando Jarvis termina',
    () async {
      await setUpWith();

      await controller().toggleListening();
      expect(input.holdingAudio, isTrue);
      input.hear('¿qué hora es?', isFinal: true);
      await controller().toggleListening();
      expect(input.holdingAudio, isTrue);

      final id = sent().single.id;
      link.reply(
        AssistantDone(
          replyTo: id,
          text: 'Son las diez.',
          provider: 'falso',
          model: 'falso',
        ),
      );
      await pumpEventQueue();

      expect(output.spoken, ['Son las diez.']);
      expect(voice().phase, VoicePhase.idle);
      expect(input.holdingAudio, isFalse);
      expect(input.audioHolds, 1);
    },
  );

  test('descartar también devuelve la música', () async {
    await setUpWith();

    await controller().toggleListening();
    await controller().discardDictation();

    expect(input.holdingAudio, isFalse);
  });
}

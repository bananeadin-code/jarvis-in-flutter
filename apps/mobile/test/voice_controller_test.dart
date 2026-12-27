import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jarvis_in_flutter/core/credentials.dart';
import 'package:jarvis_in_flutter/features/conversation/brain_link.dart';
import 'package:jarvis_in_flutter/features/conversation/conversation_controller.dart';
import 'package:jarvis_in_flutter/features/pairing/credentials_controller.dart';
import 'package:jarvis_in_flutter/features/voice/speech_input.dart';
import 'package:jarvis_in_flutter/features/voice/speech_output.dart';
import 'package:jarvis_in_flutter/features/voice/voice_controller.dart';
import 'package:jarvis_protocol/jarvis_protocol.dart';

import 'support/fakes.dart';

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

  String sentId() => (link.sent.whereType<UserMessage>().last).id;

  test('escucha, muestra lo que oye y envía la frase final', () async {
    await setUpWith();

    await controller().toggleListening();
    expect(voice().phase, VoicePhase.listening);

    input.hear('qué hora');
    expect(voice().transcript, 'qué hora');

    input.hear('qué hora es', isFinal: true);
    expect((link.sent.single as UserMessage).text, 'qué hora es');
    expect(voice().phase, VoicePhase.thinking);
  });

  test('lee la respuesta frase por frase mientras llega', () async {
    await setUpWith();
    await controller().toggleListening();
    input.hear('hola', isFinal: true);
    final speaking = Completer<void>();
    output.hold = speaking;

    link.reply(
      AssistantDelta(replyTo: sentId(), text: 'Buenas tardes, señor. '),
    );
    await pumpEventQueue();
    expect(output.spoken, ['Buenas tardes, señor.']);
    expect(voice().phase, VoicePhase.speaking);

    output.hold = null;
    speaking.complete();
    link.reply(AssistantDelta(replyTo: sentId(), text: 'Todo en orden'));
    link.reply(
      AssistantDone(
        replyTo: sentId(),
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
    await controller().toggleListening();
    input.hear('cuéntame algo', isFinal: true);
    output.hold = Completer<void>();

    link.reply(AssistantDelta(replyTo: sentId(), text: 'Había una vez. '));
    await pumpEventQueue();
    expect(voice().phase, VoicePhase.speaking);

    await controller().toggleListening();

    expect(output.stops, greaterThan(0));
    expect(link.sent.last, isA<CancelReply>());
    expect(voice().phase, VoicePhase.listening);

    link.reply(AssistantDelta(replyTo: sentId(), text: 'Un rey. '));
    await pumpEventQueue();
    expect(output.spoken, ['Había una vez.']);
  });

  test('con la voz silenciada solo muestra la respuesta', () async {
    await setUpWith();
    controller().toggleSpeakReplies();
    await controller().toggleListening();
    input.hear('hola', isFinal: true);

    link.reply(
      AssistantDone(
        replyTo: sentId(),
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
}

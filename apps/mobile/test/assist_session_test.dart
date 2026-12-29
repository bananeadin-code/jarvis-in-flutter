import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jarvis_in_flutter/core/credentials.dart';
import 'package:jarvis_in_flutter/features/assist/assist_session.dart';
import 'package:jarvis_in_flutter/features/assist/launcher_api.g.dart';
import 'package:jarvis_in_flutter/features/confirmation/confirmation.dart';
import 'package:jarvis_in_flutter/features/conversation/brain_link.dart';
import 'package:jarvis_in_flutter/features/conversation/conversation_controller.dart';
import 'package:jarvis_in_flutter/features/pairing/credentials_controller.dart';
import 'package:jarvis_in_flutter/features/voice/speech_input.dart';
import 'package:jarvis_in_flutter/features/voice/speech_output.dart';
import 'package:jarvis_in_flutter/features/voice/voice_controller.dart';
import 'package:jarvis_protocol/jarvis_protocol.dart';

import 'support/fakes.dart';

class CountingAuthenticator implements Authenticator {
  final reasons = <String>[];
  var result = true;

  @override
  Future<bool> authenticate(String reason) async {
    reasons.add(reason);
    return result;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late FakeBrainLink link;
  late FakeLauncher launcher;
  late FakeSpeechInput input;
  late CountingAuthenticator authenticator;
  late ProviderContainer container;

  Future<void> start({AssistLaunch? launch, bool locked = false}) async {
    link = FakeBrainLink();
    launcher = FakeLauncher()
      ..pending = launch
      ..locked = locked;
    input = FakeSpeechInput();
    authenticator = CountingAuthenticator();
    container = ProviderContainer(
      overrides: [
        credentialsStoreProvider.overrideWithValue(
          InMemoryCredentialsStore(testCredentials),
        ),
        brainLinkFactoryProvider.overrideWithValue((_) => link),
        speechInputProvider.overrideWithValue(input),
        speechOutputProvider.overrideWithValue(FakeSpeechOutput()),
        authenticatorProvider.overrideWithValue(authenticator),
        launcherApiProvider.overrideWithValue(launcher),
        lockPollIntervalProvider.overrideWithValue(
          const Duration(milliseconds: 10),
        ),
      ],
    );
    addTearDown(container.dispose);
    await container.read(credentialsProvider.future);
    container.listen(conversationProvider, (_, _) {});
    container.listen(voiceProvider, (_, _) {});
    container.listen(assistSessionProvider, (_, _) {});
    link.ready();
    await pumpEventQueue();
  }

  bool locked() => container.read(assistLockProvider);

  test('al abrirse como asistente empieza a escuchar', () async {
    await start(launch: AssistLaunch(locked: false));

    expect(container.read(voiceProvider).phase, VoicePhase.listening);
    expect(input.sessions, 1);
    expect(locked(), isFalse);
  });

  test('abierto de forma normal no escucha solo', () async {
    await start();

    expect(container.read(voiceProvider).phase, VoicePhase.idle);
    expect(input.sessions, 0);
  });

  test(
    'sobre la pantalla bloqueada sigue bloqueado hasta desbloquear',
    () async {
      await start(launch: AssistLaunch(locked: true), locked: true);

      expect(locked(), isTrue);
      await Future<void>.delayed(const Duration(milliseconds: 30));
      expect(locked(), isTrue);
      expect(launcher.endedLocked, 0);

      launcher.locked = false;
      await Future<void>.delayed(const Duration(milliseconds: 30));

      expect(locked(), isFalse);
      expect(launcher.endedLocked, 1);
    },
  );

  test(
    'con el teléfono bloqueado cualquier confirmación pide huella',
    () async {
      await start(launch: AssistLaunch(locked: true), locked: true);
      final controller = container.read(conversationProvider.notifier);
      await container.read(voiceProvider.notifier).discardDictation();

      controller.send('Respóndele a Ana');
      final id = link.sent.whereType<UserMessage>().single.id;
      link.reply(
        ConfirmRequest(
          confirmId: 'k1',
          replyTo: id,
          name: 'notifications_reply',
          input: const {},
          level: ApprovalLevel.confirm,
          summary: 'Enviar «llego en 10»',
        ),
      );
      await pumpEventQueue();

      controller.send('sí');
      await pumpEventQueue();

      expect(authenticator.reasons.single, contains('llego en 10'));
      final response = link.sent.whereType<ConfirmResponse>().single;
      expect(response.approved, isTrue);
      expect(response.method, ApprovalMethod.biometric);
    },
  );

  test('si la huella falla con el teléfono bloqueado no se aprueba', () async {
    await start(launch: AssistLaunch(locked: true), locked: true);
    authenticator.result = false;
    final controller = container.read(conversationProvider.notifier);
    await container.read(voiceProvider.notifier).discardDictation();

    controller.send('Llama a mamá');
    final id = link.sent.whereType<UserMessage>().single.id;
    link.reply(
      ConfirmRequest(
        confirmId: 'k2',
        replyTo: id,
        name: 'call_start',
        input: const {},
        level: ApprovalLevel.confirm,
        summary: 'Llamar a Mamá',
      ),
    );
    await pumpEventQueue();
    await controller.approve(ApprovalMethod.button);

    expect(link.sent.whereType<ConfirmResponse>().single.approved, isFalse);
  });
}

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jarvis_in_flutter/app.dart';
import 'package:jarvis_in_flutter/core/credentials.dart';
import 'package:jarvis_in_flutter/features/conversation/brain_link.dart';
import 'package:jarvis_protocol/jarvis_protocol.dart';
import 'package:material_ui/material_ui.dart';
import 'package:jarvis_in_flutter/features/voice/speech_input.dart';
import 'package:jarvis_in_flutter/features/voice/speech_output.dart';

import 'support/fakes.dart';

Widget appWith(InMemoryCredentialsStore store, FakeBrainLink link) {
  return ProviderScope(
    overrides: [
      credentialsStoreProvider.overrideWithValue(store),
      brainLinkFactoryProvider.overrideWithValue((_) => link),
      speechInputProvider.overrideWithValue(FakeSpeechInput()),
      speechOutputProvider.overrideWithValue(FakeSpeechOutput()),
    ],
    child: const JarvisApp(),
  );
}

void main() {
  testWidgets('sin credenciales muestra el emparejamiento', (tester) async {
    await tester.pumpWidget(
      appWith(InMemoryCredentialsStore(), FakeBrainLink()),
    );
    await tester.pumpAndSettle();

    expect(find.text('Emparejar con el Brain'), findsOneWidget);
    expect(find.byKey(const Key('pairing-code')), findsOneWidget);
  });

  testWidgets('con credenciales conversa por el chat', (tester) async {
    final link = FakeBrainLink();
    await tester.pumpWidget(
      appWith(InMemoryCredentialsStore(testCredentials), link),
    );
    await tester.pumpAndSettle();
    link.ready();
    await tester.pump();

    await tester.enterText(find.byKey(const Key('chat-input')), 'Hola');
    await tester.tap(find.byKey(const Key('chat-send')));
    await tester.pump();

    final sent = link.sent.single as UserMessage;
    link.reply(
      AssistantDone(
        replyTo: sent.id,
        text: 'A sus órdenes.',
        provider: 'falso',
        model: 'falso',
      ),
    );
    await tester.pump();

    expect(find.text('Hola'), findsOneWidget);
    expect(find.text('A sus órdenes.'), findsOneWidget);
  });
}

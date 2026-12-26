import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:jarvis_in_flutter/core/credentials.dart';
import 'package:jarvis_in_flutter/features/conversation/brain_link.dart';
import 'package:jarvis_protocol/jarvis_protocol.dart';

class FakeBrain {
  late HttpServer server;
  final sockets = <WebSocket>[];
  var acceptedToken = 'jdv_bueno';

  Future<void> start() async {
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.listen((request) async {
      final authorized =
          request.headers.value('authorization') == 'Bearer $acceptedToken';
      if (!authorized) {
        request.response.statusCode = 401;
        await request.response.close();
        return;
      }
      if (request.uri.path == '/me') {
        request.response.write(jsonEncode({'device': <String, Object?>{}}));
        await request.response.close();
        return;
      }
      final socket = await WebSocketTransformer.upgrade(request);
      sockets.add(socket);
      socket.add(
        const SessionReady(sessionId: 's1', deviceName: 'prueba').encode(),
      );
      socket.listen((frame) {
        final message = ClientMessage.decode(frame as String);
        if (message is UserMessage) {
          socket.add(
            AssistantDone(
              replyTo: message.id,
              text: 'eco: ${message.text}',
              provider: 'falso',
              model: 'falso',
            ).encode(),
          );
        }
      });
    });
  }

  Credentials credentials(String token) => Credentials(
    brainUrl: Uri.parse('http://localhost:${server.port}'),
    token: token,
    deviceName: 'prueba',
  );

  Future<void> stop() => server.close(force: true);
}

void main() {
  late FakeBrain brain;

  setUp(() async {
    brain = FakeBrain();
    await brain.start();
  });

  tearDown(() => brain.stop());

  test('se conecta, recibe la sesión y conversa', () async {
    final link = WebSocketBrainLink(brain.credentials('jdv_bueno'));
    addTearDown(link.close);
    final events = link.events.asBroadcastStream();

    link.start();
    await events.firstWhere((event) => event is LinkReady);
    link.send(const UserMessage(id: 'm1', text: 'hola'));
    final reply = await events.firstWhere((event) => event is LinkMessage);

    final message = (reply as LinkMessage).message as AssistantDone;
    expect(message.text, 'eco: hola');
  });

  test('avisa si el token fue revocado', () async {
    final link = WebSocketBrainLink(brain.credentials('jdv_revocado'));
    addTearDown(link.close);

    link.start();

    expect(
      await link.events.firstWhere((event) => event is LinkUnauthorized),
      isA<LinkUnauthorized>(),
    );
  });

  test('se reconecta cuando el Brain corta la conexión', () async {
    final link = WebSocketBrainLink(
      brain.credentials('jdv_bueno'),
      baseDelay: const Duration(milliseconds: 10),
    );
    addTearDown(link.close);
    final events = link.events.asBroadcastStream();

    link.start();
    await events.firstWhere((event) => event is LinkReady);
    await brain.sockets.single.close();

    await events.firstWhere((event) => event is LinkDown);
    await events.firstWhere((event) => event is LinkReady);
    expect(brain.sockets, hasLength(2));
  });
}

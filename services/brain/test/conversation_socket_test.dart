import 'dart:io';

import 'package:jarvis_brain/jarvis_brain.dart';
import 'package:jarvis_protocol/jarvis_protocol.dart';
import 'package:shelf/shelf_io.dart' as io;
import 'package:test/test.dart';
import 'package:web_socket_channel/io.dart';

import 'support/scripted_provider.dart';

void main() {
  late Directory temp;
  late HttpServer server;
  late String token;

  setUp(() async {
    temp = await Directory.systemTemp.createTemp('jarvis_ws_');
    final registry = DeviceRegistry(File('${temp.path}/devices.json'));
    token = registry.pair(registry.createPairingCode(), 'Galaxy A53')!.token;
    server = await io.serve(
      buildApp(
        registry: registry,
        provider: ScriptedProvider((_) => answer('A sus órdenes')),
      ),
      InternetAddress.loopbackIPv4,
      0,
    );
  });

  tearDown(() async {
    await server.close(force: true);
    await temp.delete(recursive: true);
  });

  Uri wsUri() => Uri.parse('ws://localhost:${server.port}/ws');

  test('conversa por WebSocket con un dispositivo emparejado', () async {
    final channel = IOWebSocketChannel.connect(
      wsUri(),
      headers: {'authorization': 'Bearer $token'},
    );
    await channel.ready;
    final messages = channel.stream
        .map((frame) => ServerMessage.decode(frame as String))
        .asBroadcastStream();

    final ready = await messages.first;
    expect(ready, isA<SessionReady>());
    expect((ready as SessionReady).deviceName, 'Galaxy A53');

    channel.sink.add(const UserMessage(id: 'm1', text: 'Hola').encode());
    final done = await messages.firstWhere((m) => m is AssistantDone);
    expect((done as AssistantDone).text, 'A sus órdenes');

    await channel.sink.close();
  });

  test('rechaza la conexión sin token', () async {
    final channel = IOWebSocketChannel.connect(wsUri());
    await expectLater(channel.ready, throwsA(isA<Exception>()));
  });
}

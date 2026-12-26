import 'dart:async';

import 'package:jarvis_in_flutter/core/credentials.dart';
import 'package:jarvis_in_flutter/features/conversation/brain_link.dart';
import 'package:jarvis_protocol/jarvis_protocol.dart';

final testCredentials = Credentials(
  brainUrl: Uri.parse('https://brain.ejemplo.ts.net'),
  token: 'jdv_prueba',
  deviceName: 'Galaxy A53',
);

class InMemoryCredentialsStore implements CredentialsStore {
  InMemoryCredentialsStore([this.saved]);

  Credentials? saved;

  @override
  Future<Credentials?> load() async => saved;

  @override
  Future<void> save(Credentials credentials) async => saved = credentials;

  @override
  Future<void> clear() async => saved = null;
}

class FakeBrainLink implements BrainLink {
  final _events = StreamController<LinkEvent>.broadcast(sync: true);
  final sent = <ClientMessage>[];
  var started = false;
  var closed = false;

  @override
  Stream<LinkEvent> get events => _events.stream;

  @override
  void start() => started = true;

  @override
  void send(ClientMessage message) => sent.add(message);

  @override
  Future<void> close() async {
    closed = true;
    await _events.close();
  }

  void emit(LinkEvent event) => _events.add(event);

  void ready() {
    emit(
      const LinkReady(SessionReady(sessionId: 's1', deviceName: 'Galaxy A53')),
    );
  }

  void reply(ServerMessage message) => emit(LinkMessage(message));
}

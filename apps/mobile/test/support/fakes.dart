import 'dart:async';

import 'package:flutter_test/flutter_test.dart';

import 'package:jarvis_in_flutter/core/credentials.dart';
import 'package:jarvis_in_flutter/features/assist/launcher_api.g.dart';
import 'package:jarvis_in_flutter/features/conversation/brain_link.dart';
import 'package:jarvis_protocol/jarvis_protocol.dart';
import 'package:jarvis_in_flutter/features/voice/speech_input.dart';
import 'package:jarvis_in_flutter/features/voice/speech_output.dart';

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

class FakeSpeechInput implements SpeechInput {
  FakeSpeechInput({this.available = true});

  final bool available;
  SpeechResultCallback? _onResult;
  SpeechDoneCallback? _onDone;
  var listening = false;
  var stopped = false;
  var sessions = 0;
  var holdingAudio = false;
  var audioHolds = 0;

  @override
  Future<bool> initialize() async => available;

  @override
  Future<void> listen({
    required SpeechResultCallback onResult,
    required SpeechDoneCallback onDone,
  }) async {
    listening = true;
    sessions++;
    _onResult = onResult;
    _onDone = onDone;
  }

  @override
  Future<void> stop() async => stopped = true;

  @override
  Future<void> cancel() async => listening = false;

  @override
  Future<void> holdAudio() async {
    holdingAudio = true;
    audioHolds++;
  }

  @override
  Future<void> releaseAudio() async => holdingAudio = false;

  void hear(String text, {bool isFinal = false}) {
    _onResult?.call(text, isFinal);
  }

  void cutByAndroid() {
    listening = false;
    _onDone?.call(null);
  }

  void fail(String error) {
    listening = false;
    _onDone?.call(error);
  }
}

class FakeSpeechOutput implements SpeechOutput {
  final spoken = <String>[];
  var stops = 0;
  Completer<void>? hold;

  @override
  Future<void> speak(String text) async {
    spoken.add(text);
    await hold?.future;
  }

  @override
  Future<void> stop() async {
    stops++;
    final pending = hold;
    hold = null;
    pending?.complete();
  }
}

class FakeLauncher extends Fake implements LauncherHostApi {
  AssistLaunch? pending;
  var locked = false;
  var endedLocked = 0;
  var settingsOpened = 0;

  @override
  Future<AssistLaunch?> takeLaunch() async {
    final launch = pending;
    pending = null;
    return launch;
  }

  @override
  Future<bool> isLocked() async => locked;

  @override
  Future<void> endLockedSession() async => endedLocked++;

  @override
  Future<void> openAssistantSettings() async => settingsOpened++;
}

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'speech_api.g.dart';

typedef SpeechResultCallback = void Function(String text, bool isFinal);

typedef SpeechDoneCallback = void Function(String? error);

abstract interface class SpeechInput {
  Future<bool> initialize();

  Future<void> listen({
    required SpeechResultCallback onResult,
    required SpeechDoneCallback onDone,
  });

  Future<void> stop();

  Future<void> cancel();

  Future<void> holdAudio();

  Future<void> releaseAudio();
}

class NativeSpeechInput implements SpeechInput, SpeechEvents {
  NativeSpeechInput([SpeechHostApi? api]) : _api = api ?? SpeechHostApi() {
    SpeechEvents.setUp(this);
  }

  static const _quiet = {'no_match', 'speech_timeout'};

  final SpeechHostApi _api;
  var _session = 0;
  SpeechResultCallback? _onResult;
  SpeechDoneCallback? _onDone;

  @override
  Future<bool> initialize() async {
    if (!await _api.hasPermission()) {
      await _api.requestPermission();
      return false;
    }
    return _api.isAvailable();
  }

  @override
  Future<void> listen({
    required SpeechResultCallback onResult,
    required SpeechDoneCallback onDone,
  }) async {
    _session++;
    _onResult = onResult;
    _onDone = onDone;
    try {
      await _api.start(_session);
    } on Exception {
      _end(_session, 'start_failed');
    }
  }

  @override
  Future<void> stop() => _api.stop();

  @override
  Future<void> cancel() {
    _session++;
    _onResult = null;
    _onDone = null;
    return _api.cancel();
  }

  @override
  Future<void> holdAudio() async {
    try {
      await _api.holdAudio();
    } on Exception {
      return;
    }
  }

  @override
  Future<void> releaseAudio() async {
    try {
      await _api.releaseAudio();
    } on Exception {
      return;
    }
  }

  @override
  void onResult(int session, String text, bool isFinal) {
    if (session == _session) {
      _onResult?.call(text, isFinal);
    }
  }

  @override
  void onEnd(int session, String? error) => _end(session, error);

  void _end(int session, String? error) {
    if (session != _session) {
      return;
    }
    final done = _onDone;
    _onDone = null;
    _onResult = null;
    done?.call(_quiet.contains(error) ? null : error);
  }
}

final speechInputProvider = Provider<SpeechInput>((ref) => NativeSpeechInput());

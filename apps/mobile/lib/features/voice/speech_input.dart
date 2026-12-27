import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:speech_to_text/speech_to_text.dart';

typedef SpeechResultCallback = void Function(String text, bool isFinal);

abstract interface class SpeechInput {
  Future<bool> initialize();

  Future<void> listen({
    required SpeechResultCallback onResult,
    required void Function() onDone,
  });

  Future<void> stop();

  Future<void> cancel();
}

class DeviceSpeechInput implements SpeechInput {
  DeviceSpeechInput([SpeechToText? speech])
    : _speech = speech ?? SpeechToText();

  final SpeechToText _speech;
  void Function()? _onDone;
  var _ready = false;

  @override
  Future<bool> initialize() async {
    if (_ready) {
      return true;
    }
    _ready = await _speech.initialize(
      onStatus: (status) {
        if (status == SpeechToText.doneStatus) {
          _finish();
        }
      },
      onError: (_) => _finish(),
    );
    return _ready;
  }

  @override
  Future<void> listen({
    required SpeechResultCallback onResult,
    required void Function() onDone,
  }) async {
    _onDone = onDone;
    await _speech.listen(
      onResult: (result) =>
          onResult(result.recognizedWords, result.finalResult),
      listenOptions: SpeechListenOptions(
        partialResults: true,
        cancelOnError: true,
        listenMode: ListenMode.dictation,
        pauseFor: const Duration(seconds: 5),
        listenFor: const Duration(seconds: 60),
      ),
    );
  }

  @override
  Future<void> stop() => _speech.stop();

  @override
  Future<void> cancel() {
    _onDone = null;
    return _speech.cancel();
  }

  void _finish() {
    final done = _onDone;
    _onDone = null;
    done?.call();
  }
}

final speechInputProvider = Provider<SpeechInput>((ref) => DeviceSpeechInput());

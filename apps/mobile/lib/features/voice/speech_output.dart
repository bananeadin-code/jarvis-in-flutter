import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_tts/flutter_tts.dart';

abstract interface class SpeechOutput {
  Future<void> speak(String text);

  Future<void> stop();
}

class DeviceSpeechOutput implements SpeechOutput {
  DeviceSpeechOutput([FlutterTts? tts]) : _tts = tts ?? FlutterTts();

  final FlutterTts _tts;
  var _ready = false;

  @override
  Future<void> speak(String text) async {
    if (!_ready) {
      await _tts.awaitSpeakCompletion(true);
      _ready = true;
    }
    await _tts.speak(text);
  }

  @override
  Future<void> stop() async {
    await _tts.stop();
  }
}

final speechOutputProvider = Provider<SpeechOutput>(
  (ref) => DeviceSpeechOutput(),
);

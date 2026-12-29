import 'package:pigeon/pigeon.dart';

@ConfigurePigeon(
  PigeonOptions(
    dartOut: 'lib/features/voice/speech_api.g.dart',
    kotlinOut: 'android/app/src/main/kotlin/com/bananeadincode/jarvis_in_flutter/SpeechApi.g.kt',
    kotlinOptions: KotlinOptions(
      package: 'com.bananeadincode.jarvis_in_flutter',
      errorClassName: 'SpeechFlutterError',
    ),
  ),
)
@HostApi()
abstract class SpeechHostApi {
  bool hasPermission();

  void requestPermission();

  bool isAvailable();

  void start(int session);

  void stop();

  void cancel();

  void holdAudio();

  void releaseAudio();
}

@FlutterApi()
abstract class SpeechEvents {
  void onResult(int session, String text, bool isFinal);

  void onEnd(int session, String? error);
}

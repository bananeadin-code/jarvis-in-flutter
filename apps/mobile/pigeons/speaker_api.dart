import 'package:pigeon/pigeon.dart';

@ConfigurePigeon(
  PigeonOptions(
    dartOut: 'lib/features/voice/speaker_api.g.dart',
    kotlinOut: 'android/app/src/main/kotlin/com/bananeadincode/jarvis_in_flutter/SpeakerApi.g.kt',
    kotlinOptions: KotlinOptions(
      package: 'com.bananeadincode.jarvis_in_flutter',
      errorClassName: 'SpeakerFlutterError',
    ),
  ),
)
class SpeakerState {
  SpeakerState({
    required this.enrolled,
    required this.takes,
    required this.minTakes,
    required this.maxTakes,
  });

  bool enrolled;
  int takes;
  int minTakes;
  int maxTakes;
}

class TakeResult {
  TakeResult({
    required this.accepted,
    required this.takes,
    required this.message,
    this.similarity,
  });

  bool accepted;
  int takes;
  String message;
  double? similarity;
}

class EnrollmentResult {
  EnrollmentResult({required this.consistency});

  double consistency;
}

class VoiceCheckResult {
  VoiceCheckResult({required this.owner, required this.score});

  bool owner;
  double score;
}

@HostApi()
abstract class SpeakerHostApi {
  SpeakerState state();

  @async
  TakeResult recordTake();

  @async
  EnrollmentResult finishEnrollment();

  void cancelEnrollment();

  void deleteProfile();

  @async
  double testVoice();

  @async
  double? modelCheck();

  @async
  VoiceCheckResult? verifyWake();
}

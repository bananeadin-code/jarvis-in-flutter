import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jarvis_in_flutter/features/voice/speaker_api.g.dart';
import 'package:jarvis_in_flutter/features/voice/speaker_verification.dart';
import 'package:jarvis_in_flutter/features/voice/voice_enrollment.dart';

class FakeSpeakerApi extends Fake implements SpeakerHostApi {
  VoiceCheckResult? result = VoiceCheckResult(owner: true, score: 0.74);
  var fails = false;

  @override
  Future<VoiceCheckResult?> verifyWake() async {
    if (fails) {
      throw PlatformException(code: 'speaker_failed');
    }
    return result;
  }
}

void main() {
  late FakeSpeakerApi api;
  late DateTime now;
  late ProviderContainer container;

  setUp(() {
    api = FakeSpeakerApi();
    now = DateTime(2026, 12, 30, 18);
    container = ProviderContainer(
      overrides: [
        speakerApiProvider.overrideWithValue(api),
        voiceCheckClockProvider.overrideWithValue(() => now),
      ],
    );
    addTearDown(container.dispose);
  });

  SpeakerVerification verification() =>
      container.read(speakerVerificationProvider.notifier);

  test('entrega la verificación una sola vez', () async {
    await verification().verifyWake();
    final check = verification().take();
    expect(check?.owner, isTrue);
    expect(check?.score, 0.74);
    expect(verification().take(), isNull);
  });

  test('descarta una verificación antigua', () async {
    await verification().verifyWake();
    now = now.add(const Duration(minutes: 3));
    expect(verification().take(), isNull);
  });

  test('sin huella o con error no hay verificación', () async {
    api.result = null;
    await verification().verifyWake();
    expect(container.read(speakerVerificationProvider), isNull);
    api
      ..result = VoiceCheckResult(owner: false, score: 0.1)
      ..fails = true;
    await verification().verifyWake();
    expect(verification().take(), isNull);
  });
}

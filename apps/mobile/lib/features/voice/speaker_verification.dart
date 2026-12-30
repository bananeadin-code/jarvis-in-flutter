import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:jarvis_protocol/jarvis_protocol.dart';

import 'speaker_api.g.dart';
import 'voice_enrollment.dart';

class PendingVoiceCheck {
  const PendingVoiceCheck(this.check, this.at);

  final VoiceCheck check;
  final DateTime at;
}

final voiceCheckClockProvider = Provider<DateTime Function()>(
  (ref) => DateTime.now,
);

class SpeakerVerification extends Notifier<PendingVoiceCheck?> {
  static const maxAge = Duration(minutes: 2);

  @override
  PendingVoiceCheck? build() => null;

  Future<void> verifyWake() async {
    final VoiceCheckResult? result;
    try {
      result = await ref.read(speakerApiProvider).verifyWake();
    } on Object {
      return;
    }
    if (result == null || !ref.mounted) {
      return;
    }
    state = PendingVoiceCheck(
      VoiceCheck(owner: result.owner, score: result.score),
      ref.read(voiceCheckClockProvider)(),
    );
  }

  VoiceCheck? take() {
    final pending = state;
    state = null;
    if (pending == null) {
      return null;
    }
    final age = ref.read(voiceCheckClockProvider)().difference(pending.at);
    return age <= maxAge ? pending.check : null;
  }
}

final speakerVerificationProvider =
    NotifierProvider<SpeakerVerification, PendingVoiceCheck?>(
      SpeakerVerification.new,
    );

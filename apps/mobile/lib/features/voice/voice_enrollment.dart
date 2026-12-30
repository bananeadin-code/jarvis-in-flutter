import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'speaker_api.g.dart';
import 'speech_api.g.dart';

class VoiceEnrollmentState {
  const VoiceEnrollmentState({
    this.enrolled = false,
    this.takes = 0,
    this.minTakes = 10,
    this.maxTakes = 20,
    this.busy = false,
    this.message,
    this.similarity,
    this.consistency,
    this.testScore,
    this.modelScore,
  });

  final bool enrolled;
  final int takes;
  final int minTakes;
  final int maxTakes;
  final bool busy;
  final String? message;
  final double? similarity;
  final double? consistency;
  final double? testScore;
  final double? modelScore;

  bool get canFinish => !busy && takes >= minTakes;

  bool get canRecord => !busy && takes < maxTakes;

  VoiceEnrollmentState copyWith({
    bool? enrolled,
    int? takes,
    int? minTakes,
    int? maxTakes,
    bool? busy,
    String? Function()? message,
    double? Function()? similarity,
    double? Function()? consistency,
    double? Function()? testScore,
    double? Function()? modelScore,
  }) => VoiceEnrollmentState(
    enrolled: enrolled ?? this.enrolled,
    takes: takes ?? this.takes,
    minTakes: minTakes ?? this.minTakes,
    maxTakes: maxTakes ?? this.maxTakes,
    busy: busy ?? this.busy,
    message: message == null ? this.message : message(),
    similarity: similarity == null ? this.similarity : similarity(),
    consistency: consistency == null ? this.consistency : consistency(),
    testScore: testScore == null ? this.testScore : testScore(),
    modelScore: modelScore == null ? this.modelScore : modelScore(),
  );
}

enum VoiceMatch { recognized, doubtful, unknown }

VoiceMatch matchFor(double score) => switch (score) {
  >= 0.5 => VoiceMatch.recognized,
  >= 0.35 => VoiceMatch.doubtful,
  _ => VoiceMatch.unknown,
};

class VoiceEnrollmentController extends Notifier<VoiceEnrollmentState> {
  late SpeakerHostApi _api;
  late Future<void> Function() _requestPermission;

  @override
  VoiceEnrollmentState build() {
    _api = ref.read(speakerApiProvider);
    _requestPermission = ref.read(microphonePermissionProvider);
    final api = _api;
    ref.onDispose(() => unawaited(api.cancelEnrollment().catchError((_) {})));
    Future.microtask(refresh);
    return const VoiceEnrollmentState();
  }

  Future<void> refresh() => _run(() async {
    _apply(await _api.state());
  });

  Future<void> recordTake() => _run(() async {
    final result = await _api.recordTake();
    _update(
      (current) => current.copyWith(
        takes: result.takes,
        message: () => result.message,
        similarity: () => result.similarity,
      ),
    );
  });

  Future<void> finish() => _run(() async {
    final result = await _api.finishEnrollment();
    _apply(await _api.state());
    _update(
      (current) => current.copyWith(
        consistency: () => result.consistency,
        similarity: () => null,
        message: () => 'Tu voz ha quedado registrada.',
      ),
    );
  });

  Future<void> cancel() => _run(() async {
    await _api.cancelEnrollment();
    _apply(await _api.state());
    _update(
      (current) =>
          current.copyWith(message: () => null, similarity: () => null),
    );
  });

  Future<void> delete() => _run(() async {
    await _api.deleteProfile();
    _apply(await _api.state());
    _update(
      (current) => current.copyWith(
        message: () => 'Tu voz se ha borrado de este teléfono.',
        consistency: () => null,
        testScore: () => null,
        similarity: () => null,
      ),
    );
  });

  Future<void> testVoice() => _run(() async {
    final score = await _api.testVoice();
    _update(
      (current) =>
          current.copyWith(testScore: () => score, message: () => null),
    );
  });

  Future<void> checkModel() => _run(() async {
    final score = await _api.modelCheck();
    _update(
      (current) => current.copyWith(
        modelScore: () => score,
        message: () => score == null
            ? 'Esta versión de la app no incluye los datos de referencia.'
            : null,
      ),
    );
  });

  void _apply(SpeakerState native) {
    _update(
      (current) => current.copyWith(
        enrolled: native.enrolled,
        takes: native.takes,
        minTakes: native.minTakes,
        maxTakes: native.maxTakes,
      ),
    );
  }

  void _update(VoiceEnrollmentState Function(VoiceEnrollmentState) change) {
    if (ref.mounted) {
      state = change(state);
    }
  }

  Future<void> _run(Future<void> Function() action) async {
    if (state.busy) {
      return;
    }
    _update((current) => current.copyWith(busy: true));
    try {
      await action();
    } on PlatformException catch (error) {
      if (error.code == 'no_permission') {
        await _requestPermission();
        _update(
          (current) => current.copyWith(
            message: () =>
                'Concede el permiso de micrófono y vuelve a intentarlo.',
          ),
        );
      } else {
        _update((current) => current.copyWith(message: () => error.message));
      }
    } finally {
      _update((current) => current.copyWith(busy: false));
    }
  }
}

final speakerApiProvider = Provider<SpeakerHostApi>((ref) => SpeakerHostApi());

final microphonePermissionProvider = Provider<Future<void> Function()>(
  (ref) => SpeechHostApi().requestPermission,
);

final voiceEnrollmentProvider =
    NotifierProvider.autoDispose<
      VoiceEnrollmentController,
      VoiceEnrollmentState
    >(VoiceEnrollmentController.new);

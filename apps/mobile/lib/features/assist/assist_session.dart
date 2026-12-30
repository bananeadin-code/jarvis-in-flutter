import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../voice/speaker_verification.dart';
import '../voice/voice_controller.dart';
import 'launcher_api.g.dart';

class AssistLock extends Notifier<bool> {
  @override
  bool build() => false;

  void set(bool locked) => state = locked;
}

final assistLockProvider = NotifierProvider<AssistLock, bool>(AssistLock.new);

final launcherApiProvider = Provider<LauncherHostApi>(
  (ref) => LauncherHostApi(),
);

final lockPollIntervalProvider = Provider<Duration>(
  (ref) => const Duration(seconds: 1),
);

class AssistSession extends Notifier<void> {
  late LauncherHostApi _api;
  AppLifecycleListener? _lifecycle;
  Timer? _poll;

  @override
  void build() {
    _api = ref.read(launcherApiProvider);
    _lifecycle = AppLifecycleListener(onResume: () => unawaited(check()));
    ref.onDispose(() {
      _lifecycle?.dispose();
      _poll?.cancel();
    });
    unawaited(Future<void>.microtask(check));
  }

  Future<void> check() async {
    final AssistLaunch? launch;
    try {
      launch = await _api.takeLaunch();
    } on Object {
      return;
    }
    if (launch == null) {
      await _refreshLock();
      return;
    }
    ref.read(assistLockProvider.notifier).set(launch.locked);
    unawaited(ref.read(speakerVerificationProvider.notifier).verifyWake());
    if (launch.locked) {
      _startPolling();
    }
    final voice = ref.read(voiceProvider);
    if (voice.phase != VoicePhase.listening) {
      await ref.read(voiceProvider.notifier).toggleListening();
    }
  }

  void _startPolling() {
    _poll?.cancel();
    _poll = Timer.periodic(
      ref.read(lockPollIntervalProvider),
      (_) => unawaited(_refreshLock()),
    );
  }

  Future<void> _refreshLock() async {
    if (!ref.read(assistLockProvider)) {
      return;
    }
    final bool locked;
    try {
      locked = await _api.isLocked();
    } on Object {
      return;
    }
    if (locked) {
      return;
    }
    _poll?.cancel();
    ref.read(assistLockProvider.notifier).set(false);
    try {
      await _api.endLockedSession();
    } on Object {
      return;
    }
  }
}

final assistSessionProvider = NotifierProvider<AssistSession, void>(
  AssistSession.new,
);

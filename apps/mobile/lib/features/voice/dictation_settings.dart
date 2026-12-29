import 'package:flutter_riverpod/flutter_riverpod.dart';

class DictationSettings {
  const DictationSettings({
    this.autoSendAfter = const Duration(seconds: 4),
    this.giveUpAfter = const Duration(seconds: 8),
    this.restartDelay = const Duration(milliseconds: 300),
    this.retryDelay = const Duration(milliseconds: 700),
    this.maxFailures = 3,
  });

  final Duration autoSendAfter;
  final Duration giveUpAfter;
  final Duration restartDelay;
  final Duration retryDelay;
  final int maxFailures;
}

final dictationSettingsProvider = Provider<DictationSettings>(
  (ref) => const DictationSettings(),
);

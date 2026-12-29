import 'package:pigeon/pigeon.dart';

@ConfigurePigeon(
  PigeonOptions(
    dartOut: 'lib/features/assist/wake_api.g.dart',
    kotlinOut: 'android/app/src/main/kotlin/com/bananeadincode/jarvis_in_flutter/WakeApi.g.kt',
    kotlinOptions: KotlinOptions(
      package: 'com.bananeadincode.jarvis_in_flutter',
      errorClassName: 'WakeFlutterError',
    ),
  ),
)
class WakeState {
  WakeState({
    required this.enabled,
    required this.running,
    required this.customModel,
  });

  bool enabled;
  bool running;
  bool customModel;
}

@HostApi()
abstract class WakeHostApi {
  WakeState state();

  WakeState setEnabled(bool enabled);
}

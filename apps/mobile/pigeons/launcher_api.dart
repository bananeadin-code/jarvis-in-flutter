import 'package:pigeon/pigeon.dart';

@ConfigurePigeon(
  PigeonOptions(
    dartOut: 'lib/features/assist/launcher_api.g.dart',
    kotlinOut: 'android/app/src/main/kotlin/com/bananeadincode/jarvis_in_flutter/LauncherApi.g.kt',
    kotlinOptions: KotlinOptions(
      package: 'com.bananeadincode.jarvis_in_flutter',
      errorClassName: 'LauncherFlutterError',
    ),
  ),
)
class AssistLaunch {
  AssistLaunch({required this.locked});

  bool locked;
}

@HostApi()
abstract class LauncherHostApi {
  AssistLaunch? takeLaunch();

  bool isLocked();

  void endLockedSession();

  void openAssistantSettings();
}

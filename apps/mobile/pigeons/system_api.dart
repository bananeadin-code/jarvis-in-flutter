import 'package:pigeon/pigeon.dart';

@ConfigurePigeon(
  PigeonOptions(
    dartOut: 'lib/features/tools/system_api.g.dart',
    kotlinOut: 'android/app/src/main/kotlin/com/bananeadincode/jarvis_in_flutter/SystemApi.g.kt',
    kotlinOptions: KotlinOptions(
      package: 'com.bananeadincode.jarvis_in_flutter',
      errorClassName: 'SystemFlutterError',
    ),
  ),
)
class ShizukuState {
  ShizukuState({
    required this.installed,
    required this.running,
    required this.granted,
  });

  bool installed;
  bool running;
  bool granted;
}

@HostApi()
abstract class SystemHostApi {
  ShizukuState shizukuState();

  void requestShizuku();

  @async
  int setWifi(bool enabled);

  @async
  int setMobileData(bool enabled);

  @async
  int setBluetooth(bool enabled);

  @async
  int setBrightness(int level);

  @async
  int setAutoBrightness(bool enabled);

  @async
  int lockScreen();
}

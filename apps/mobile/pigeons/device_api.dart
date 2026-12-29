import 'package:pigeon/pigeon.dart';

@ConfigurePigeon(
  PigeonOptions(
    dartOut: 'lib/features/tools/device_api.g.dart',
    kotlinOut: 'android/app/src/main/kotlin/com/bananeadincode/jarvis_in_flutter/DeviceApi.g.kt',
    kotlinOptions: KotlinOptions(
      package: 'com.bananeadincode.jarvis_in_flutter',
      errorClassName: 'DeviceFlutterError',
    ),
  ),
)
enum RingerMode { normal, vibrate, silent }

enum DndMode { off, priority, alarms, total }

enum ActiveNetwork { none, wifi, mobile, other }

enum MediaFocus { any, playlist, artist, album, song }

enum AudioStream { ring, alarm, notification, call }

class StreamVolume {
  StreamVolume({required this.level, required this.max});

  int level;
  int max;
}

class DeviceStatus {
  DeviceStatus({
    required this.battery,
    required this.charging,
    required this.torch,
    required this.ringer,
    required this.dnd,
    required this.policyAccess,
    required this.brightness,
    required this.brightnessMax,
    required this.autoBrightness,
    required this.wifi,
    required this.bluetooth,
    required this.network,
    required this.audioOutputs,
    required this.background,
  });

  int battery;
  bool charging;
  bool torch;
  RingerMode ringer;
  DndMode dnd;
  bool policyAccess;
  int brightness;
  int brightnessMax;
  bool autoBrightness;
  bool wifi;
  bool bluetooth;
  ActiveNetwork network;
  List<String> audioOutputs;
  bool background;
}

class LaunchableApp {
  LaunchableApp({required this.label, required this.packageName});

  String label;
  String packageName;
}

@HostApi()
abstract class DeviceHostApi {
  DeviceStatus status();

  void setTorch(bool enabled);

  bool hasPolicyAccess();

  void openPolicySettings();

  void setDnd(DndMode mode);

  void setRinger(RingerMode mode);

  bool setAlarm(int hour, int minute, String? label, List<int> days);

  bool setTimer(int seconds, String? label);

  List<LaunchableApp> launchableApps();

  bool openApp(String packageName);

  bool playFromSearch(
    String query,
    MediaFocus focus,
    String? artist,
    String? packageName,
  );

  bool navigate(String destination, String mode);

  StreamVolume streamVolume(AudioStream stream);

  StreamVolume setStreamVolume(AudioStream stream, int level);

  bool canDrawOverlays();

  void openOverlaySettings();
}

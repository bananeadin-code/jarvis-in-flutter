import 'package:pigeon/pigeon.dart';

@ConfigurePigeon(
  PigeonOptions(
    dartOut: 'lib/features/tools/notifications_api.g.dart',
    kotlinOut: 'android/app/src/main/kotlin/com/bananeadincode/jarvis_in_flutter/NotificationsApi.g.kt',
    kotlinOptions: KotlinOptions(
      package: 'com.bananeadincode.jarvis_in_flutter',
      errorClassName: 'NotificationsFlutterError',
    ),
  ),
)
class DeviceNotification {
  DeviceNotification({
    required this.key,
    required this.packageName,
    required this.appName,
    required this.postedAt,
    required this.canReply,
    this.title,
    this.text,
  });

  String key;
  String packageName;
  String appName;
  int postedAt;
  bool canReply;
  String? title;
  String? text;
}

class NowPlaying {
  NowPlaying({
    required this.packageName,
    required this.appName,
    required this.playing,
    this.title,
    this.artist,
    this.album,
  });

  String packageName;
  String appName;
  bool playing;
  String? title;
  String? artist;
  String? album;
}

@HostApi()
abstract class NotificationsHostApi {
  bool hasAccess();

  void openAccessSettings();

  List<DeviceNotification> active();

  NowPlaying? nowPlaying();

  void reply(String key, String text);
}

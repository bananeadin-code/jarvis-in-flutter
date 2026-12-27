import 'package:pigeon/pigeon.dart';

@ConfigurePigeon(
  PigeonOptions(
    dartOut: 'lib/features/tools/media_api.g.dart',
    kotlinOut: 'android/app/src/main/kotlin/com/bananeadincode/jarvis_in_flutter/MediaApi.g.kt',
    kotlinOptions: KotlinOptions(
      package: 'com.bananeadincode.jarvis_in_flutter',
    ),
  ),
)
enum MediaCommand { play, pause, toggle, next, previous }

class VolumeState {
  VolumeState({required this.level, required this.max});

  int level;
  int max;
}

@HostApi()
abstract class MediaHostApi {
  void send(MediaCommand command);

  bool isPlaying();

  VolumeState volume();

  VolumeState setVolume(int level);
}

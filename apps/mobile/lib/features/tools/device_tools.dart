import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'media_tools.dart';
import 'notification_tools.dart';
import 'phone_tools.dart';
import 'system_tools.dart';

typedef DeviceTool = Future<Map<String, Object?>> Function(
  Map<String, Object?> input,
);

Future<Map<String, Object?>> deviceTime(Map<String, Object?> input) async {
  final now = DateTime.now();
  return {
    'fechaHora': now.toIso8601String(),
    'zonaHoraria': now.timeZoneName,
    'diferenciaUtcMinutos': now.timeZoneOffset.inMinutes,
  };
}

final deviceToolsProvider = Provider<Map<String, DeviceTool>>((ref) {
  final media = ref.watch(mediaToolsProvider);
  final notifications = ref.watch(notificationToolsProvider);
  final system = ref.watch(systemToolsProvider);
  final phone = ref.watch(phoneToolsProvider);
  return {
    'device_time': deviceTime,
    'media_control': media.control,
    'media_volume': media.volume,
    'media_now_playing': notifications.nowPlaying,
    'notifications_read': notifications.read,
    'notifications_reply': notifications.reply,
    'connectivity_set': system.setConnectivity,
    'device_status': phone.status,
    'flashlight_set': phone.flashlight,
    'dnd_set': phone.doNotDisturb,
    'ringer_set': phone.ringer,
    'alarm_set': phone.alarm,
    'timer_set': phone.timer,
    'app_open': phone.openApp,
    'media_play_search': phone.playSearch,
    'maps_navigate': phone.navigate,
    'brightness_set': phone.brightness,
    'screen_lock': phone.lockScreen,
  };
});

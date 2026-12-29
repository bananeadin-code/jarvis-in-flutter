import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../assist/wake_tools.dart';

import 'assist_tools.dart';
import 'comms_tools.dart';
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
  final comms = ref.watch(commsToolsProvider);
  final assist = ref.watch(assistToolsProvider);
  final wake = ref.watch(wakeToolsProvider);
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
    'contacts_find': comms.findContacts,
    'whatsapp_send': comms.sendWhatsApp,
    'sms_send': comms.sendSms,
    'call_start': comms.call,
    'call_answer': comms.answerCall,
    'call_end': comms.endCall,
    'location_get': comms.location,
    'system_toggle': system.toggle,
    'volume_set': phone.volume,
    'bluetooth_devices': system.bluetoothDevices,
    'bluetooth_connect': system.bluetoothConnect,
    'driving_mode': assist.driving,
    'reminder_set': assist.addReminder,
    'reminder_list': assist.reminders,
    'reminder_cancel': assist.cancelReminder,
    'calendar_events': assist.events,
    'calendar_add': assist.addEvent,
    'wake_word': wake.handle,
  };
});

import 'package:pigeon/pigeon.dart';

@ConfigurePigeon(
  PigeonOptions(
    dartOut: 'lib/features/tools/comms_api.g.dart',
    kotlinOut: 'android/app/src/main/kotlin/com/bananeadincode/jarvis_in_flutter/CommsApi.g.kt',
    kotlinOptions: KotlinOptions(
      package: 'com.bananeadincode.jarvis_in_flutter',
      errorClassName: 'CommsFlutterError',
    ),
  ),
)
enum WhatsAppResult { sent, notInstalled, noService, wrongChat, timeout }

class CommsPermissions {
  CommsPermissions({
    required this.contacts,
    required this.calls,
    required this.answerCalls,
    required this.sms,
    required this.location,
    required this.whatsAppService,
  });

  bool contacts;
  bool calls;
  bool answerCalls;
  bool sms;
  bool location;
  bool whatsAppService;
}

class ContactPhone {
  ContactPhone({
    required this.name,
    required this.number,
    required this.mobile,
    this.label,
  });

  String name;
  String number;
  bool mobile;
  String? label;
}

class DeviceLocation {
  DeviceLocation({
    required this.latitude,
    required this.longitude,
    required this.accuracy,
    required this.time,
  });

  double latitude;
  double longitude;
  double accuracy;
  int time;
}

@HostApi()
abstract class CommsHostApi {
  CommsPermissions permissions();

  void requestPermissions();

  void openAccessibilitySettings();

  List<ContactPhone> contacts();

  bool call(String number);

  void sendSms(String number, String text);

  bool answerCall();

  bool endCall();

  @async
  DeviceLocation? location();

  @async
  WhatsAppResult sendWhatsApp(String number, String text, String contactName);
}

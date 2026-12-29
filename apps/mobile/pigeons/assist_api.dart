import 'package:pigeon/pigeon.dart';

@ConfigurePigeon(
  PigeonOptions(
    dartOut: 'lib/features/tools/assist_api.g.dart',
    kotlinOut: 'android/app/src/main/kotlin/com/bananeadincode/jarvis_in_flutter/AssistApi.g.kt',
    kotlinOptions: KotlinOptions(
      package: 'com.bananeadincode.jarvis_in_flutter',
      errorClassName: 'AssistFlutterError',
    ),
  ),
)
class DrivingState {
  DrivingState({
    required this.active,
    required this.manual,
    required this.carConnected,
    this.carName,
  });

  bool active;
  bool manual;
  bool carConnected;
  String? carName;
}

class Reminder {
  Reminder({required this.id, required this.message, required this.at});

  String id;
  String message;
  int at;
}

class CalendarEvent {
  CalendarEvent({
    required this.title,
    required this.start,
    required this.end,
    required this.allDay,
    this.location,
    this.calendar,
  });

  String title;
  int start;
  int end;
  bool allDay;
  String? location;
  String? calendar;
}

@HostApi()
abstract class AssistHostApi {
  DrivingState drivingState();

  DrivingState setDriving(bool active);

  String? rememberCurrentCar();

  void forgetCar();

  bool hasCalendarAccess();

  bool hasNotificationPermission();

  Reminder addReminder(String message, int at);

  List<Reminder> reminders();

  bool cancelReminder(String id);

  List<CalendarEvent> events(int from, int to);

  CalendarEvent addEvent(
    String title,
    int start,
    int end,
    bool allDay,
    String? location,
  );
}

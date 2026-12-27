import 'package:flutter_riverpod/flutter_riverpod.dart';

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

final deviceToolsProvider = Provider<Map<String, DeviceTool>>(
  (ref) => {'device_time': deviceTime},
);

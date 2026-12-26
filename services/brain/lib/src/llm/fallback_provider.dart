import 'dart:convert';
import 'dart:io';

import 'model_provider.dart';

class FallbackProvider implements ModelProvider {
  FallbackProvider(this.primary, this.fallback, {StringSink? log})
    : _log = log ?? stdout;

  final ModelProvider primary;
  final ModelProvider fallback;
  final StringSink _log;

  @override
  String get name => '${primary.name}>${fallback.name}';

  @override
  bool get isAvailable => primary.isAvailable || fallback.isAvailable;

  @override
  Stream<ModelEvent> stream(ModelRequest request) async* {
    if (primary.isAvailable) {
      var started = false;
      try {
        await for (final event in primary.stream(request)) {
          if (event is TextDelta) {
            started = true;
          }
          yield event;
        }
        return;
      } on Exception catch (error) {
        if (started) {
          rethrow;
        }
        _report('primary_failed', error.toString());
      }
    } else {
      _report('primary_unavailable', null);
    }
    yield* fallback.stream(request);
  }

  @override
  void close() {
    primary.close();
    fallback.close();
  }

  void _report(String reason, String? detail) {
    _log.writeln(
      jsonEncode({
        'time': DateTime.now().toUtc().toIso8601String(),
        'level': 'warn',
        'event': 'model_fallback',
        'from': primary.name,
        'to': fallback.name,
        'reason': reason,
        'detail': ?detail,
      }),
    );
  }
}

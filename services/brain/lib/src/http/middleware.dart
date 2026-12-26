import 'dart:convert';
import 'dart:io';

import 'package:shelf/shelf.dart';

Middleware structuredLogs() {
  return (Handler inner) {
    return (Request request) async {
      final watch = Stopwatch()..start();
      final response = await inner(request);
      stdout.writeln(
        jsonEncode({
          'time': DateTime.now().toUtc().toIso8601String(),
          'level': 'info',
          'method': request.method,
          'path': '/${request.url.path}',
          'status': response.statusCode,
          'ms': watch.elapsedMilliseconds,
        }),
      );
      return response;
    };
  };
}

Middleware errorBoundary() {
  return (Handler inner) {
    return (Request request) async {
      try {
        return await inner(request);
      } on HijackException {
        rethrow;
      } catch (error, stack) {
        stderr.writeln(
          jsonEncode({
            'time': DateTime.now().toUtc().toIso8601String(),
            'level': 'error',
            'path': '/${request.url.path}',
            'error': error.toString(),
            'stack': stack.toString(),
          }),
        );
        return Response.internalServerError(
          body: jsonEncode({'error': 'internal_error'}),
          headers: {'content-type': 'application/json'},
        );
      }
    };
  };
}

import 'dart:convert';

import 'package:shelf/shelf.dart';

const _jsonHeaders = {'content-type': 'application/json'};

Response jsonResponse(int status, Object? body) {
  return Response(status, body: jsonEncode(body), headers: _jsonHeaders);
}

Response jsonError(int status, String code) {
  return jsonResponse(status, {'error': code});
}

Future<Map<String, Object?>?> readJsonObject(
  Request request, {
  int maxBytes = 4096,
}) async {
  final length = request.contentLength;
  if (length != null && length > maxBytes) {
    return null;
  }
  final text = await request.readAsString();
  if (text.length > maxBytes) {
    return null;
  }
  try {
    final json = jsonDecode(text);
    return json is Map<String, Object?> ? json : null;
  } on FormatException {
    return null;
  }
}

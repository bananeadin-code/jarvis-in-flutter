import 'dart:convert';

import 'package:jarvis_brain/jarvis_brain.dart';
import 'package:shelf/shelf.dart';
import 'package:test/test.dart';

void main() {
  final app = buildApp();

  Future<Response> get(String path) {
    return Future.value(
      app(Request('GET', Uri.parse('http://localhost$path'))),
    );
  }

  test('GET /health responde ok', () async {
    final response = await get('/health');
    expect(response.statusCode, 200);
    expect(response.headers['content-type'], 'application/json');
    expect(jsonDecode(await response.readAsString()), {'status': 'ok'});
  });

  test('una ruta desconocida responde 404', () async {
    final response = await get('/no-existe');
    expect(response.statusCode, 404);
  });
}

import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:jarvis_brain/jarvis_brain.dart';
import 'package:shelf/shelf.dart';
import 'package:test/test.dart';

final tools = ToolRegistry(const [
  ToolDefinition(
    name: 'device_time',
    description: 'hora',
    risk: RiskLevel.free,
  ),
  ToolDefinition(
    name: 'borrar_todo',
    description: 'prohibida',
    risk: RiskLevel.forbidden,
  ),
]);

Request rpc(
  String? token,
  Map<String, Object?> body, {
  Map<String, String> headers = const {},
}) {
  return Request(
    'POST',
    Uri.parse('http://127.0.0.1/mcp'),
    headers: {
      'authorization': ?token == null ? null : 'Bearer $token',
      ...headers,
    },
    body: jsonEncode(body),
  );
}

Future<Map<String, Object?>> decode(Response response) async {
  return jsonDecode(await response.readAsString()) as Map<String, Object?>;
}

void main() {
  late McpToolServer server;
  late String token;
  late List<String> calls;

  setUp(() {
    calls = [];
    server = McpToolServer(tools);
    token = server.grant((name, input) async {
      calls.add('$name ${jsonEncode(input)}');
      return name == 'device_time'
          ? const ToolOutcome('{"hora":"10:00"}')
          : const ToolOutcome('no permitido', isError: true);
    });
  });

  test('rechaza peticiones sin un permiso vigente', () async {
    final initialize = {'jsonrpc': '2.0', 'id': 1, 'method': 'initialize'};

    expect((await server.handle(rpc(null, initialize))).statusCode, 401);
    expect((await server.handle(rpc('falso', initialize))).statusCode, 401);
    expect(
      (await server.handle(
        rpc(token, initialize, headers: {'origin': 'https://evil.example'}),
      )).statusCode,
      403,
    );

    server.revoke(token);
    expect((await server.handle(rpc(token, initialize))).statusCode, 401);
  });

  test('negocia la versión y acepta notificaciones', () async {
    final response = await decode(
      await server.handle(
        rpc(token, {
          'jsonrpc': '2.0',
          'id': 1,
          'method': 'initialize',
          'params': {'protocolVersion': '2025-11-25'},
        }),
      ),
    );
    final notification = await server.handle(
      rpc(token, {'jsonrpc': '2.0', 'method': 'notifications/initialized'}),
    );

    expect(response['result'], containsPair('protocolVersion', '2025-11-25'));
    expect(notification.statusCode, 202);
  });

  test('lista solo las herramientas que no están prohibidas', () async {
    final response = await decode(
      await server.handle(
        rpc(token, {'jsonrpc': '2.0', 'id': 2, 'method': 'tools/list'}),
      ),
    );

    final listed = (response['result']! as Map)['tools'] as List;
    expect(listed.map((tool) => (tool as Map)['name']), ['device_time']);
  });

  test('envía cada llamada al ejecutor de la respuesta', () async {
    final ok = await decode(
      await server.handle(
        rpc(token, {
          'jsonrpc': '2.0',
          'id': 3,
          'method': 'tools/call',
          'params': {
            'name': 'device_time',
            'arguments': {'formato': 'corto'},
          },
        }),
      ),
    );
    final denied = await decode(
      await server.handle(
        rpc(token, {
          'jsonrpc': '2.0',
          'id': 4,
          'method': 'tools/call',
          'params': {'name': 'borrar_todo'},
        }),
      ),
    );

    expect(calls, ['device_time {"formato":"corto"}', 'borrar_todo {}']);
    expect(ok['result'], {
      'content': [
        {'type': 'text', 'text': '{"hora":"10:00"}'},
      ],
      'isError': false,
    });
    expect((denied['result']! as Map)['isError'], isTrue);
  });

  test('responde con error a un método desconocido', () async {
    final response = await decode(
      await server.handle(
        rpc(token, {'jsonrpc': '2.0', 'id': 5, 'method': 'resources/list'}),
      ),
    );

    expect((response['error']! as Map)['code'], -32601);
  });

  test('escucha solo en la interfaz local', () async {
    await server.start();
    addTearDown(server.close);

    final response = await http.post(
      server.url,
      headers: {'authorization': 'Bearer $token'},
      body: jsonEncode({'jsonrpc': '2.0', 'id': 6, 'method': 'ping'}),
    );

    expect(server.url.host, '127.0.0.1');
    expect(jsonDecode(response.body), {
      'jsonrpc': '2.0',
      'id': 6,
      'result': <String, Object?>{},
    });
  });
}

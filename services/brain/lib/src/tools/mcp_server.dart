import 'dart:convert';
import 'dart:io';

import 'package:shelf/shelf.dart';
import 'package:shelf/shelf_io.dart' as io;

import '../auth/secrets.dart';
import 'tool_executor.dart';
import 'tool_registry.dart';

class McpToolServer {
  McpToolServer(this.tools);

  static const serverName = 'jarvis';
  static const _versions = {'2025-11-25', '2025-06-18', '2025-03-26'};
  static const _defaultVersion = '2025-06-18';

  final ToolRegistry tools;
  final _grants = <String, ToolExecutor>{};
  HttpServer? _server;

  Uri get url {
    final server = _server;
    if (server == null) {
      throw StateError('El servidor MCP no está iniciado');
    }
    return Uri.parse('http://127.0.0.1:${server.port}/mcp');
  }

  Future<void> start() async {
    _server ??= await io.serve(handle, InternetAddress.loopbackIPv4, 0);
  }

  Future<void> close() async {
    _grants.clear();
    await _server?.close(force: true);
    _server = null;
  }

  String grant(ToolExecutor executor) {
    final token = generateToken('jmcp_');
    _grants[token] = executor;
    return token;
  }

  void revoke(String token) => _grants.remove(token);

  Map<String, Object?> clientConfig(String token) => {
    'mcpServers': {
      serverName: {
        'type': 'http',
        'url': url.toString(),
        'headers': {'Authorization': 'Bearer $token'},
      },
    },
  };

  static String toolName(String name) => 'mcp__${serverName}__$name';

  Future<Response> handle(Request request) async {
    if (request.url.path != 'mcp') {
      return Response.notFound(null);
    }
    if (request.headers.containsKey('origin')) {
      return Response.forbidden(null);
    }
    final executor = _executorFor(request.headers['authorization']);
    if (executor == null) {
      return Response.unauthorized(null);
    }
    if (request.method != 'POST') {
      return Response(405, headers: {'allow': 'POST'});
    }

    final Object? message;
    try {
      message = jsonDecode(await request.readAsString());
    } on FormatException {
      return _json(_error(null, -32700, 'JSON inválido'));
    }
    if (message is! Map<String, Object?> || message['jsonrpc'] != '2.0') {
      return _json(_error(null, -32600, 'Petición JSON-RPC inválida'));
    }
    if (!message.containsKey('id')) {
      return Response(202);
    }
    final id = message['id'];
    final params = message['params'];
    final arguments = params is Map<String, Object?>
        ? params
        : const <String, Object?>{};
    return _json(switch (message['method']) {
      'initialize' => _result(id, _initialize(arguments)),
      'ping' => _result(id, const {}),
      'tools/list' => _result(id, {'tools': tools.mcpTools}),
      'tools/call' => await _call(id, arguments, executor),
      _ => _error(id, -32601, 'Método no soportado'),
    });
  }

  ToolExecutor? _executorFor(String? header) {
    const prefix = 'Bearer ';
    if (header == null || !header.startsWith(prefix)) {
      return null;
    }
    return _grants[header.substring(prefix.length)];
  }

  Map<String, Object?> _initialize(Map<String, Object?> params) {
    final requested = params['protocolVersion'];
    return {
      'protocolVersion': _versions.contains(requested)
          ? requested
          : _defaultVersion,
      'capabilities': {
        'tools': {'listChanged': false},
      },
      'serverInfo': {'name': serverName, 'version': '1.0.0'},
    };
  }

  Future<Map<String, Object?>> _call(
    Object? id,
    Map<String, Object?> params,
    ToolExecutor executor,
  ) async {
    final name = params['name'];
    if (name is! String) {
      return _error(id, -32602, 'Falta el nombre de la herramienta');
    }
    final rawInput = params['arguments'];
    final input = rawInput is Map<String, Object?>
        ? rawInput
        : const <String, Object?>{};
    final outcome = await executor(name, input);
    return _result(id, {
      'content': [
        {'type': 'text', 'text': outcome.content},
      ],
      'isError': outcome.isError,
    });
  }

  Map<String, Object?> _result(Object? id, Map<String, Object?> result) => {
    'jsonrpc': '2.0',
    'id': id,
    'result': result,
  };

  Map<String, Object?> _error(Object? id, int code, String message) => {
    'jsonrpc': '2.0',
    'id': id,
    'error': {'code': code, 'message': message},
  };

  Response _json(Map<String, Object?> body) => Response.ok(
    jsonEncode(body),
    headers: {'content-type': 'application/json'},
  );
}

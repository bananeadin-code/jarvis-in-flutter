import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

import 'package:jarvis_brain/jarvis_brain.dart';
import 'package:test/test.dart';

late Directory temp;

Future<String> fakeClaude(String output) async {
  final script = File('${temp.path}/fake_claude.sh');
  await script.writeAsString('''
#!/bin/sh
cat > "\$(dirname "\$0")/stdin.txt"
printf '%s\n' "\$@" > "\$(dirname "\$0")/args.txt"
env | cut -d= -f1 | sort > "\$(dirname "\$0")/env.txt"
cat <<'EOF'
$output
EOF
''');
  await Process.run('chmod', ['+x', script.path]);
  return script.path;
}

ClaudeCodeProvider providerFor(String executable, {McpToolServer? toolServer}) {
  return ClaudeCodeProvider(
    oauthToken: 'token-de-prueba',
    workingDirectory: temp.path,
    configDirectory: temp.path,
    model: 'claude-opus-5-5',
    executable: executable,
    toolServer: toolServer,
  );
}

const request = ModelRequest(
  system: 'sistema',
  messages: [
    {'role': 'user', 'content': 'hola'},
  ],
);

void main() {
  setUp(() async {
    temp = await Directory.systemTemp.createTemp('jarvis_cc_');
  });

  tearDown(() async {
    await temp.delete(recursive: true);
  });

  test(
    'transmite el texto, lee el uso y los límites de la suscripción',
    () async {
      final provider = providerFor(
        await fakeClaude(
          '''
{"type":"system","subtype":"init","model":"claude-opus-5-5"}
{"type":"stream_event","event":{"type":"content_block_delta","index":0,"delta":{"type":"text_delta","text":"Hola, "}}}
{"type":"stream_event","event":{"type":"content_block_delta","index":0,"delta":{"type":"text_delta","text":"señor"}}}
{"type":"stream_event","event":{"type":"message_delta","delta":{"stop_reason":"end_turn"}}}
{"type":"rate_limit_event","rate_limit_info":{"status":"allowed","unifiedWindows":{"five_hour":{"utilization":0.3},"seven_day":{"utilization":0.5}}}}
{"type":"result","subtype":"success","is_error":false,"result":"Hola, señor","total_cost_usd":0.01,"usage":{"input_tokens":3,"output_tokens":7,"cache_read_input_tokens":900}}''',
        ),
      );

      final events = await provider.stream(request).toList();

      expect(events.whereType<TextDelta>().map((e) => e.text), [
        'Hola, ',
        'señor',
      ]);
      final turn = events.whereType<TurnCompleted>().single.turn;
      expect(turn.provider, 'claude-code');
      expect(turn.text, 'Hola, señor');
      expect(turn.usage.outputTokens, 7);
      expect(turn.usage.cacheReadInputTokens, 900);
      expect(turn.metadata['five_hour_utilization'], 0.3);
      expect(provider.limits?.highest, 0.5);
      expect(provider.isAvailable, isTrue);
      expect(await File('${temp.path}/stdin.txt').readAsString(), 'hola');
    },
  );

  test('no pasa la API key al proceso de Claude Code', () async {
    final provider = providerFor(
      await fakeClaude(
        '{"type":"result","subtype":"success","is_error":false,"result":"ok"}',
      ),
    );

    await provider.stream(request).toList();

    final variables = await File('${temp.path}/env.txt').readAsLines();
    expect(variables, contains('CLAUDE_CODE_OAUTH_TOKEN'));
    expect(variables, contains('CLAUDE_CONFIG_DIR'));
    expect(variables, contains('DISABLE_UPDATES'));
    expect(variables, contains('MCP_TOOL_TIMEOUT'));
    expect(variables, isNot(contains('ANTHROPIC_API_KEY')));
  });

  test('convierte un resultado con error en una excepción', () async {
    final provider = providerFor(
      await fakeClaude(
        '{"type":"result","subtype":"success","is_error":true,"result":"Not logged in"}',
      ),
    );

    await expectLater(
      provider.stream(request).toList(),
      throwsA(
        isA<ClaudeCodeException>().having(
          (e) => e.message,
          'message',
          'Not logged in',
        ),
      ),
    );
  });

  test('deja de estar disponible cerca del límite', () async {
    final provider = providerFor(
      await fakeClaude('''
{"type":"rate_limit_event","rate_limit_info":{"status":"allowed","unifiedWindows":{"five_hour":{"utilization":0.92}}}}
{"type":"result","subtype":"success","is_error":false,"result":"ok"}'''),
    );

    await provider.stream(request).toList();

    expect(provider.isAvailable, isFalse);
  });

  test('convierte el historial en una transcripción', () {
    final transcript = renderTranscript([
      {'role': 'user', 'content': 'hola'},
      {
        'role': 'assistant',
        'content': [
          {'type': 'thinking', 'thinking': '', 'signature': 'x'},
          {'type': 'text', 'text': 'Buenas tardes'},
        ],
      },
      {'role': 'user', 'content': '¿qué hora es?'},
    ]);

    expect(
      transcript,
      'Historial de la conversación hasta ahora:\n'
      'Usuario: hola\n'
      'Jarvis: Buenas tardes\n'
      '\n'
      'Mensaje actual del usuario:\n'
      '¿qué hora es?',
    );
  });

  test('omite del historial los mensajes sin texto', () {
    final transcript = renderTranscript([
      {'role': 'user', 'content': 'hola'},
      {
        'role': 'user',
        'content': [
          {'type': 'tool_result', 'tool_use_id': 't1', 'content': '{}'},
        ],
      },
      {'role': 'user', 'content': 'gracias'},
    ]);

    expect(transcript, isNot(contains('Usuario: \n')));
  });

  test(
    'da las herramientas por MCP con un permiso que caduca al terminar',
    () async {
      final server = McpToolServer(deviceTools);
      await server.start();
      addTearDown(server.close);
      final provider = providerFor(
        await fakeClaude(
          '''
{"type":"stream_event","event":{"type":"message_start"}}
{"type":"stream_event","event":{"type":"content_block_delta","index":0,"delta":{"type":"text_delta","text":"Déjeme ver."}}}
{"type":"stream_event","event":{"type":"message_delta","delta":{"stop_reason":"tool_use"}}}
{"type":"stream_event","event":{"type":"message_start"}}
{"type":"stream_event","event":{"type":"content_block_delta","index":0,"delta":{"type":"text_delta","text":"Son las diez."}}}
{"type":"stream_event","event":{"type":"message_delta","delta":{"stop_reason":"end_turn"}}}
{"type":"result","subtype":"success","is_error":false,"result":"Son las diez."}''',
        ),
        toolServer: server,
      );

      final events = await provider
          .stream(
            ModelRequest(
              system: 'sistema',
              messages: const [
                {'role': 'user', 'content': 'hola'},
              ],
              tools: deviceTools.apiTools,
              runTool: (name, input) async => const ToolOutcome('{}'),
            ),
          )
          .toList();

      final turn = events.whereType<TurnCompleted>().single.turn;
      expect(turn.text, 'Déjeme ver. Son las diez.');
      expect(turn.stopReason, 'end_turn');

      final args = await File('${temp.path}/args.txt').readAsLines();
      expect(args[args.indexOf('--allowedTools') + 1].split(','), [
        for (final tool in deviceTools.all) 'mcp__jarvis__${tool.name}',
      ]);
      final config = jsonDecode(
        args[args.indexOf('--mcp-config') + 1],
      ) as Map<String, Object?>;
      final jarvis = (config['mcpServers']! as Map)['jarvis'] as Map;
      expect(jarvis['url'], server.url.toString());

      final authorization = (jarvis['headers'] as Map)['Authorization'];
      final response = await http.post(
        server.url,
        headers: {'authorization': authorization as String},
        body: jsonEncode({'jsonrpc': '2.0', 'id': 1, 'method': 'ping'}),
      );
      expect(response.statusCode, 401);
    },
  );

  test('sin herramientas no configura MCP', () async {
    final server = McpToolServer(deviceTools);
    await server.start();
    addTearDown(server.close);
    final provider = providerFor(
      await fakeClaude(
        '{"type":"result","subtype":"success","is_error":false,"result":"ok"}',
      ),
      toolServer: server,
    );

    await provider.stream(request).toList();

    final args = await File('${temp.path}/args.txt').readAsLines();
    expect(args, isNot(contains('--mcp-config')));
  });
}

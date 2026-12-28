import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import '../tools/mcp_server.dart';
import 'model_provider.dart';

class ClaudeCodeException implements Exception {
  const ClaudeCodeException(this.message);

  final String message;

  @override
  String toString() => 'ClaudeCodeException: $message';
}

class SubscriptionLimits {
  const SubscriptionLimits({
    required this.status,
    required this.fiveHour,
    required this.sevenDay,
  });

  factory SubscriptionLimits.fromJson(Map<String, Object?> json) {
    final windows = json['unifiedWindows'];
    double? utilization(String window) {
      if (windows is! Map<String, Object?>) {
        return null;
      }
      final entry = windows[window];
      if (entry is! Map<String, Object?>) {
        return null;
      }
      final value = entry['utilization'];
      return value is num ? value.toDouble() : null;
    }

    return SubscriptionLimits(
      status: json['status'] as String? ?? 'unknown',
      fiveHour: utilization('five_hour'),
      sevenDay: utilization('seven_day'),
    );
  }

  final String status;
  final double? fiveHour;
  final double? sevenDay;

  double get highest => max(fiveHour ?? 0, sevenDay ?? 0);
}

String renderTranscript(List<Map<String, Object?>> messages) {
  if (messages.isEmpty) {
    return '';
  }
  final current = _textOf(messages.last);
  if (messages.length == 1) {
    return current;
  }
  final transcript = StringBuffer(
    'Historial de la conversación hasta ahora:\n',
  );
  for (final message in messages.sublist(0, messages.length - 1)) {
    final text = _textOf(message);
    if (text.isEmpty) {
      continue;
    }
    final speaker = message['role'] == 'assistant' ? 'Jarvis' : 'Usuario';
    transcript.writeln('$speaker: $text');
  }
  transcript
    ..writeln()
    ..writeln('Mensaje actual del usuario:')
    ..write(current);
  return transcript.toString();
}

String _textOf(Map<String, Object?> message) {
  final content = message['content'];
  if (content is String) {
    return content;
  }
  if (content is List<Object?>) {
    return content
        .whereType<Map<String, Object?>>()
        .where((block) => block['type'] == 'text')
        .map((block) => block['text'])
        .whereType<String>()
        .join();
  }
  return '';
}

class ClaudeCodeProvider implements ModelProvider {
  ClaudeCodeProvider({
    required this._oauthToken,
    required this.workingDirectory,
    required this.configDirectory,
    required this.model,
    this.effort = 'low',
    this.executable = 'claude',
    this.maxUtilization = 0.8,
    this.toolServer,
  });

  static const _inheritedVariables = ['PATH', 'HOME', 'LANG', 'TZ'];
  static const mcpToolTimeoutMs = 180000;

  final String model;
  final String effort;
  final String executable;
  final String workingDirectory;
  final String configDirectory;
  final double maxUtilization;
  final McpToolServer? toolServer;
  final String _oauthToken;
  SubscriptionLimits? _limits;

  SubscriptionLimits? get limits => _limits;

  @override
  String get name => 'claude-code';

  @override
  bool get isAvailable {
    final limits = _limits;
    if (limits == null) {
      return true;
    }
    return limits.status == 'allowed' && limits.highest < maxUtilization;
  }

  @override
  void close() {}

  @override
  Stream<ModelEvent> stream(ModelRequest request) async* {
    final server = toolServer;
    final runTool = request.runTool;
    final grant = server != null && runTool != null && request.tools.isNotEmpty
        ? server.grant(runTool)
        : null;
    final Process process;
    try {
      process = await Process.start(
        executable,
        [
          ..._arguments(request.system),
          if (server != null && grant != null)
            ..._toolArguments(server, grant, request.tools),
        ],
        workingDirectory: workingDirectory,
        environment: _environment(),
        includeParentEnvironment: false,
      );
    } catch (_) {
      if (grant != null) {
        server?.revoke(grant);
      }
      rethrow;
    }
    try {
      final errors = process.stderr.transform(utf8.decoder).join();
      process.stdin.write(renderTranscript(request.messages));
      await process.stdin.close();

      var servedBy = model;
      String? stopReason;
      Map<String, Object?>? result;
      final text = StringBuffer();

      final lines = process.stdout
          .transform(utf8.decoder)
          .transform(const LineSplitter());
      await for (final line in lines) {
        Object? data;
        try {
          data = jsonDecode(line);
        } on FormatException {
          continue;
        }
        if (data is! Map<String, Object?>) {
          continue;
        }
        switch (data['type']) {
          case 'system' when data['subtype'] == 'init':
            servedBy = data['model'] as String? ?? servedBy;
          case 'stream_event':
            final event = data['event'];
            if (event is! Map<String, Object?>) {
              continue;
            }
            if (event['type'] == 'message_start' && text.isNotEmpty) {
              text.write(' ');
              yield const TextDelta(' ');
              continue;
            }
            final delta = event['delta'];
            if (delta is! Map<String, Object?>) {
              continue;
            }
            if (event['type'] == 'content_block_delta' &&
                delta['type'] == 'text_delta') {
              final chunk = delta['text'] as String;
              text.write(chunk);
              yield TextDelta(chunk);
            } else if (event['type'] == 'message_delta') {
              stopReason = delta['stop_reason'] as String? ?? stopReason;
            }
          case 'rate_limit_event':
            final info = data['rate_limit_info'];
            if (info is Map<String, Object?>) {
              _limits = SubscriptionLimits.fromJson(info);
            }
          case 'result':
            result = data;
        }
      }

      final exitCode = await process.exitCode;
      final finalResult = result;
      if (finalResult == null) {
        throw ClaudeCodeException(
          'Claude Code terminó sin resultado (código $exitCode): '
          '${(await errors).trim()}',
        );
      }
      if (finalResult['is_error'] == true) {
        throw ClaudeCodeException(
          finalResult['result'] as String? ?? 'Error desconocido',
        );
      }

      final usage = finalResult['usage'];
      final reply = text.isNotEmpty
          ? text.toString()
          : finalResult['result'] as String? ?? '';
      final limits = _limits;
      yield TurnCompleted(
        ModelTurn(
          provider: name,
          model: servedBy,
          content: [
            {'type': 'text', 'text': reply},
          ],
          stopReason: stopReason == null || stopReason == 'tool_use'
              ? 'end_turn'
              : stopReason,
          usage: usage is Map<String, Object?>
              ? const ModelUsage().merge(usage)
              : const ModelUsage(),
          metadata: {
            'reported_cost_usd': finalResult['total_cost_usd'],
            if (limits != null) ...{
              'five_hour_utilization': limits.fiveHour,
              'seven_day_utilization': limits.sevenDay,
            },
          },
        ),
      );
    } finally {
      process.kill();
      if (grant != null) {
        server?.revoke(grant);
      }
    }
  }

  List<String> _toolArguments(
    McpToolServer server,
    String grant,
    List<Map<String, Object?>> tools,
  ) => [
    '--mcp-config',
    jsonEncode(server.clientConfig(grant)),
    '--allowedTools',
    tools
        .map((tool) => McpToolServer.toolName(tool['name']! as String))
        .join(','),
  ];

  List<String> _arguments(String system) => [
    '-p',
    '--output-format',
    'stream-json',
    '--verbose',
    '--include-partial-messages',
    '--tools',
    '',
    '--strict-mcp-config',
    '--setting-sources',
    '',
    '--permission-mode',
    'dontAsk',
    '--permission-prompts',
    'none',
    '--no-session-persistence',
    '--system-prompt',
    system,
    '--model',
    model,
    '--effort',
    effort,
  ];

  Map<String, String> _environment() {
    final parent = Platform.environment;
    return {
      for (final key in _inheritedVariables) key: ?parent[key],
      'CLAUDE_CONFIG_DIR': configDirectory,
      'CLAUDE_CODE_OAUTH_TOKEN': _oauthToken,
      'DISABLE_UPDATES': '1',
      'MCP_TOOL_TIMEOUT': '$mcpToolTimeoutMs',
    };
  }
}

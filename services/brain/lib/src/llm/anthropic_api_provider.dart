import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import 'model_provider.dart';
import 'sse.dart';

class AnthropicApiException implements Exception {
  const AnthropicApiException(this.statusCode, this.type, this.message);

  final int? statusCode;
  final String type;
  final String message;

  bool get isRetryable {
    final code = statusCode;
    return code != null && (code == 429 || code >= 500);
  }

  @override
  String toString() => 'AnthropicApiException($statusCode, $type): $message';
}

class AnthropicApiProvider implements ModelProvider {
  AnthropicApiProvider({
    required this._apiKey,
    required this.model,
    this.effort = 'low',
    this.maxTokens = 64000,
    this.maxRetries = 2,
    this.retryDelay = const Duration(seconds: 1),
    http.Client? client,
    Uri? baseUrl,
  }) : _client = client ?? http.Client(),
       _endpoint = (baseUrl ?? Uri.parse('https://api.anthropic.com')).resolve(
         '/v1/messages',
       );

  static const apiVersion = '2026-10-21';
  static const _fallbackBeta = 'server-side-fallback-2026-07-01';
  static const _fallbackModels = {
    'claude-opus-5-5',
    'claude-opus-5',
    'claude-sonnet-5-5',
    'claude-fable-5-1',
    'claude-fable-5-2',
  };

  final String model;
  final String effort;
  final int maxTokens;
  final int maxRetries;
  final Duration retryDelay;
  final String _apiKey;
  final http.Client _client;
  final Uri _endpoint;

  @override
  String get name => 'anthropic-api';

  @override
  bool get isAvailable => true;

  bool get _usesFallbacks => _fallbackModels.contains(model);

  @override
  Stream<ModelEvent> stream(ModelRequest request) async* {
    final response = await _send(request);
    final blocks = <int, Map<String, Object?>>{};
    final partialJson = <int, StringBuffer>{};
    var usage = const ModelUsage();
    var servedBy = model;
    String? stopReason;

    await for (final event in parseSse(response.stream)) {
      final data = jsonDecode(event.data);
      if (data is! Map<String, Object?>) {
        continue;
      }
      switch (data['type']) {
        case 'message_start':
          final message = data['message'];
          if (message is Map<String, Object?>) {
            servedBy = message['model'] as String? ?? servedBy;
            final messageUsage = message['usage'];
            if (messageUsage is Map<String, Object?>) {
              usage = usage.merge(messageUsage);
            }
          }
        case 'content_block_start':
          final index = data['index'] as int;
          final block = data['content_block'] as Map<String, Object?>;
          blocks[index] = Map<String, Object?>.of(block);
        case 'content_block_delta':
          final block = blocks[data['index'] as int];
          final delta = data['delta'];
          if (block == null || delta is! Map<String, Object?>) {
            continue;
          }
          switch (delta['type']) {
            case 'text_delta':
              final text = delta['text'] as String;
              block['text'] = '${block['text'] ?? ''}$text';
              yield TextDelta(text);
            case 'thinking_delta':
              block['thinking'] =
                  '${block['thinking'] ?? ''}${delta['thinking'] ?? ''}';
            case 'signature_delta':
              block['signature'] = delta['signature'];
            case 'input_json_delta':
              partialJson
                  .putIfAbsent(data['index'] as int, StringBuffer.new)
                  .write(delta['partial_json'] ?? '');
          }
        case 'content_block_stop':
          final index = data['index'] as int;
          final json = partialJson.remove(index);
          if (json != null && json.isNotEmpty) {
            blocks[index]?['input'] = jsonDecode(json.toString());
          }
        case 'message_delta':
          final delta = data['delta'];
          if (delta is Map<String, Object?>) {
            stopReason = delta['stop_reason'] as String? ?? stopReason;
          }
          final deltaUsage = data['usage'];
          if (deltaUsage is Map<String, Object?>) {
            usage = usage.merge(deltaUsage);
          }
        case 'error':
          final error = data['error'];
          final details = error is Map<String, Object?>
              ? error
              : const <String, Object?>{};
          throw AnthropicApiException(
            null,
            details['type'] as String? ?? 'stream_error',
            details['message'] as String? ?? 'Error en el stream',
          );
      }
    }

    final order = blocks.keys.toList()..sort();
    yield TurnCompleted(
      ModelTurn(
        provider: name,
        model: servedBy,
        content: [for (final index in order) blocks[index]!],
        stopReason: stopReason,
        usage: usage,
      ),
    );
  }

  @override
  void close() => _client.close();

  Map<String, String> get _headers => {
    'content-type': 'application/json',
    'x-api-key': _apiKey,
    'anthropic-version': apiVersion,
    if (_usesFallbacks) 'anthropic-beta': _fallbackBeta,
  };

  Map<String, Object?> _body(ModelRequest request) => {
    'model': model,
    'max_tokens': maxTokens,
    'stream': true,
    'cache_control': {'type': 'ephemeral'},
    'system': request.system,
    'messages': request.messages,
    if (request.tools.isNotEmpty) 'tools': request.tools,
    'output_config': {'effort': effort},
    if (_usesFallbacks) 'fallbacks': 'default',
  };

  Future<http.StreamedResponse> _send(ModelRequest request) async {
    final body = jsonEncode(_body(request));
    for (var attempt = 0; ; attempt++) {
      final httpRequest = http.Request('POST', _endpoint)
        ..headers.addAll(_headers)
        ..body = body;

      final http.StreamedResponse response;
      try {
        response = await _client.send(httpRequest);
      } on http.ClientException {
        if (attempt >= maxRetries) {
          rethrow;
        }
        await Future<void>.delayed(_backoff(attempt, null));
        continue;
      }

      if (response.statusCode == 200) {
        return response;
      }
      final error = await _readError(response);
      if (!error.isRetryable || attempt >= maxRetries) {
        throw error;
      }
      await Future<void>.delayed(
        _backoff(attempt, response.headers['retry-after']),
      );
    }
  }

  Duration _backoff(int attempt, String? retryAfter) {
    final seconds = int.tryParse(retryAfter ?? '');
    if (seconds != null) {
      return Duration(seconds: seconds);
    }
    return retryDelay * (1 << attempt);
  }

  Future<AnthropicApiException> _readError(
    http.StreamedResponse response,
  ) async {
    final text = await response.stream.bytesToString();
    Object? json;
    try {
      json = jsonDecode(text);
    } on FormatException {
      json = null;
    }
    if (json is Map<String, Object?>) {
      final error = json['error'];
      if (error is Map<String, Object?>) {
        return AnthropicApiException(
          response.statusCode,
          error['type'] as String? ?? 'api_error',
          error['message'] as String? ?? text,
        );
      }
    }
    return AnthropicApiException(response.statusCode, 'api_error', text);
  }
}

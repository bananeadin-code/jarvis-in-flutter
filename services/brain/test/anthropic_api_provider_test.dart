import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:jarvis_brain/jarvis_brain.dart';
import 'package:test/test.dart';

String sse(List<Map<String, Object?>> events) {
  return events
      .map((e) => 'event: ${e['type']}\ndata: ${jsonEncode(e)}\n\n')
      .join();
}

http.StreamedResponse reply(String body, [int status = 200]) {
  return http.StreamedResponse(Stream.value(utf8.encode(body)), status);
}

AnthropicApiProvider providerWith(MockClient client) {
  return AnthropicApiProvider(
    apiKey: 'test-key',
    model: 'claude-opus-5-5',
    client: client,
    retryDelay: Duration.zero,
  );
}

const request = ModelRequest(
  system: 'sistema',
  messages: [
    {'role': 'user', 'content': 'hola'},
  ],
);

final textStream = sse([
  {
    'type': 'message_start',
    'message': {
      'model': 'claude-opus-5-5',
      'usage': {
        'input_tokens': 10,
        'cache_read_input_tokens': 90,
        'output_tokens': 1,
      },
    },
  },
  {
    'type': 'content_block_start',
    'index': 0,
    'content_block': {'type': 'text', 'text': ''},
  },
  {
    'type': 'content_block_delta',
    'index': 0,
    'delta': {'type': 'text_delta', 'text': 'Buenas '},
  },
  {
    'type': 'content_block_delta',
    'index': 0,
    'delta': {'type': 'text_delta', 'text': 'tardes'},
  },
  {'type': 'content_block_stop', 'index': 0},
  {
    'type': 'message_delta',
    'delta': {'stop_reason': 'end_turn'},
    'usage': {'output_tokens': 5},
  },
  {'type': 'message_stop'},
]);

void main() {
  test('transmite el texto y arma el turno completo', () async {
    late http.BaseRequest sent;
    late Map<String, Object?> body;
    final client = MockClient.streaming((req, bodyStream) async {
      sent = req;
      body =
          jsonDecode(await bodyStream.bytesToString()) as Map<String, Object?>;
      return reply(textStream);
    });

    final events = await providerWith(client).stream(request).toList();

    expect(events.whereType<TextDelta>().map((e) => e.text), [
      'Buenas ',
      'tardes',
    ]);
    final turn = events.whereType<TurnCompleted>().single.turn;
    expect(turn.text, 'Buenas tardes');
    expect(turn.stopReason, 'end_turn');
    expect(turn.usage.inputTokens, 10);
    expect(turn.usage.cacheReadInputTokens, 90);
    expect(turn.usage.outputTokens, 5);

    expect(sent.headers['x-api-key'], 'test-key');
    expect(sent.headers['anthropic-version'], AnthropicApiProvider.apiVersion);
    expect(body['stream'], isTrue);
    expect(body['system'], 'sistema');
    expect(body['fallbacks'], 'default');
  });

  test(
    'conserva el razonamiento firmado y arma las llamadas a herramientas',
    () async {
      final client = MockClient.streaming((req, bodyStream) async {
        return reply(
          sse([
            {
              'type': 'message_start',
              'message': {
                'model': 'claude-opus-5-5',
                'usage': <String, Object?>{},
              },
            },
            {
              'type': 'content_block_start',
              'index': 0,
              'content_block': {
                'type': 'thinking',
                'thinking': '',
                'signature': '',
              },
            },
            {
              'type': 'content_block_delta',
              'index': 0,
              'delta': {'type': 'signature_delta', 'signature': 'firma'},
            },
            {'type': 'content_block_stop', 'index': 0},
            {
              'type': 'content_block_start',
              'index': 1,
              'content_block': {
                'type': 'tool_use',
                'id': 'toolu_1',
                'name': 'buscar',
                'input': <String, Object?>{},
              },
            },
            {
              'type': 'content_block_delta',
              'index': 1,
              'delta': {
                'type': 'input_json_delta',
                'partial_json': '{"consulta": "cl',
              },
            },
            {
              'type': 'content_block_delta',
              'index': 1,
              'delta': {'type': 'input_json_delta', 'partial_json': 'ima"}'},
            },
            {'type': 'content_block_stop', 'index': 1},
            {
              'type': 'message_delta',
              'delta': {'stop_reason': 'tool_use'},
              'usage': {'output_tokens': 20},
            },
          ]),
        );
      });

      final events = await providerWith(client).stream(request).toList();
      final turn = events.whereType<TurnCompleted>().single.turn;

      expect(turn.stopReason, 'tool_use');
      expect(turn.content.first['signature'], 'firma');
      expect(turn.toolCalls.single['input'], {'consulta': 'clima'});
    },
  );

  test('reintenta cuando la API está saturada', () async {
    var attempts = 0;
    final client = MockClient.streaming((req, bodyStream) async {
      attempts++;
      if (attempts == 1) {
        return reply(
          jsonEncode({
            'type': 'error',
            'error': {'type': 'overloaded_error', 'message': 'Overloaded'},
          }),
          529,
        );
      }
      return reply(textStream);
    });

    final events = await providerWith(client).stream(request).toList();

    expect(attempts, 2);
    expect(events.whereType<TurnCompleted>().single.turn.text, 'Buenas tardes');
  });

  test('no reintenta un error de autenticación', () async {
    var attempts = 0;
    final client = MockClient.streaming((req, bodyStream) async {
      attempts++;
      return reply(
        jsonEncode({
          'type': 'error',
          'error': {
            'type': 'authentication_error',
            'message': 'invalid x-api-key',
          },
        }),
        401,
      );
    });

    await expectLater(
      providerWith(client).stream(request).toList(),
      throwsA(
        isA<AnthropicApiException>()
            .having((e) => e.statusCode, 'statusCode', 401)
            .having((e) => e.type, 'type', 'authentication_error'),
      ),
    );
    expect(attempts, 1);
  });
}

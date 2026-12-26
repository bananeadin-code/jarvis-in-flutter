import 'dart:convert';
import 'dart:io';

import 'package:jarvis_brain/jarvis_brain.dart';

Future<void> main() async {
  final config = Config.fromEnvironment();
  final provider = AnthropicApiProvider(
    apiKey: config.requireApiKey(),
    model: config.model,
    effort: config.effort,
  );
  final messages = <Map<String, Object?>>[];
  final lines = stdin.transform(utf8.decoder).transform(const LineSplitter());

  stdout.write('tú> ');
  await for (final line in lines) {
    final input = line.trim();
    if (input == '/salir') {
      break;
    }
    if (input.isEmpty) {
      stdout.write('tú> ');
      continue;
    }

    messages.add({'role': 'user', 'content': input});
    stdout.write('jarvis> ');
    try {
      final request = ModelRequest(system: jarvisPersona, messages: messages);
      await for (final event in provider.stream(request)) {
        switch (event) {
          case TextDelta(:final text):
            stdout.write(text);
          case TurnCompleted(:final turn):
            stdout.writeln();
            if (turn.stopReason == 'refusal' || turn.content.isEmpty) {
              messages.removeLast();
              stdout.writeln('(Jarvis no puede responder a eso)');
            } else {
              messages.add(turn.toAssistantMessage());
            }
            logUsage(turn, provider: provider.name, sink: stderr);
        }
      }
    } on AnthropicApiException catch (error) {
      messages.removeLast();
      stderr.writeln('\n$error');
    }
    stdout.write('tú> ');
  }

  provider.close();
}

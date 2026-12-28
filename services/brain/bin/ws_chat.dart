import 'dart:convert';
import 'dart:io';

import 'package:jarvis_brain/jarvis_brain.dart';
import 'package:jarvis_protocol/jarvis_protocol.dart';
import 'package:web_socket_channel/io.dart';

Future<void> main() async {
  final config = Config.fromEnvironment();
  final token = Platform.environment['JARVIS_DEVICE_TOKEN'];
  if (token == null || token.isEmpty) {
    stderr.writeln('Falta la variable JARVIS_DEVICE_TOKEN');
    exit(64);
  }

  final base = Uri.parse(config.brainUrl);
  final uri = base.replace(
    scheme: base.scheme == 'https' ? 'wss' : 'ws',
    path: '/ws',
  );
  final channel = IOWebSocketChannel.connect(
    uri,
    headers: {'authorization': 'Bearer $token'},
  );
  try {
    await channel.ready;
  } on Exception catch (error) {
    stderr.writeln('No pude conectar con el Brain: $error');
    exit(1);
  }

  var counter = 0;
  var leaving = false;
  String? pending;
  void prompt() => stdout.write('tú> ');

  channel.stream.listen(
    (frame) {
      switch (ServerMessage.decode(frame as String)) {
        case SessionReady(:final deviceName, :final sessionId):
          stdout.writeln('Conectado como $deviceName (sesión $sessionId)');
          stdout.writeln('Escribe /cancelar para cortar una respuesta.');
          prompt();
        case AssistantDelta(:final text):
          stdout.write(text);
        case AssistantDone(:final provider):
          stdout.writeln();
          stderr.writeln('[$provider]');
          pending = null;
          prompt();
        case ConfirmRequest(:final confirmId, :final summary):
          stderr.writeln(
            '[confirmación no disponible en la terminal: $summary]',
          );
          channel.sink.add(
            ConfirmResponse(confirmId: confirmId, approved: false).encode(),
          );
        case ToolRequest(:final callId, :final name):
          stderr.writeln('[herramienta $name no disponible en la terminal]');
          channel.sink.add(
            ToolResult(
              callId: callId,
              error: 'El cliente de terminal no ejecuta herramientas.',
            ).encode(),
          );
        case ServerError(:final code, :final message):
          stdout.writeln();
          stderr.writeln('Error $code: $message');
          pending = null;
          prompt();
      }
    },
    onDone: () {
      if (!leaving) {
        stderr.writeln('\nEl Brain cerró la conexión.');
        exit(0);
      }
    },
  );

  final lines = stdin.transform(utf8.decoder).transform(const LineSplitter());
  await for (final line in lines) {
    final input = line.trim();
    if (input == '/salir') {
      break;
    }
    final current = pending;
    if (input == '/cancelar') {
      if (current != null) {
        channel.sink.add(CancelReply(replyTo: current).encode());
      }
      continue;
    }
    if (input.isEmpty) {
      prompt();
      continue;
    }
    counter++;
    final id = 'm$counter';
    pending = id;
    stdout.write('jarvis> ');
    channel.sink.add(UserMessage(id: id, text: input).encode());
  }

  leaving = true;
  await channel.sink.close();
  exit(0);
}

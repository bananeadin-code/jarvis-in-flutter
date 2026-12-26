import 'dart:async';
import 'dart:io';

import 'package:jarvis_brain/jarvis_brain.dart';
import 'package:shelf/shelf_io.dart' as io;

Future<void> main() async {
  final config = Config.fromEnvironment();
  final server = await io.serve(
    buildApp(),
    InternetAddress.anyIPv4,
    config.port,
  );
  stdout.writeln(
    'Brain escuchando en el puerto ${server.port} (${config.environment})',
  );

  final shutdown = Completer<void>();
  for (final signal in [ProcessSignal.sigint, ProcessSignal.sigterm]) {
    signal.watch().listen((_) {
      if (!shutdown.isCompleted) {
        shutdown.complete();
      }
    });
  }

  await shutdown.future;
  stdout.writeln('Apagando el Brain');
  await server.close();
  exit(0);
}

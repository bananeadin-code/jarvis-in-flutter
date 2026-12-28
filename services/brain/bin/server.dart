import 'dart:async';
import 'dart:io';

import 'package:jarvis_brain/jarvis_brain.dart';
import 'package:shelf/shelf_io.dart' as io;

Future<void> main() async {
  final config = Config.fromEnvironment();
  final registry = DeviceRegistry(File(config.devicesFile));
  if (config.adminToken == null || config.adminToken!.isEmpty) {
    stderr.writeln(
      'JARVIS_ADMIN_TOKEN no está definido: las rutas /admin están desactivadas',
    );
  }
  final tools = deviceTools;
  final toolServer = McpToolServer(tools);
  if (config.provider == 'subscription') {
    await toolServer.start();
  }
  final provider = buildModelProvider(config, toolServer: toolServer);
  final profile = File(config.profileFile);
  final hasProfile = profile.existsSync();
  final system = buildSystemPrompt(
    profile: hasProfile ? profile.readAsStringSync() : null,
  );
  final server = await io.serve(
    buildApp(
      registry: registry,
      adminToken: config.adminToken,
      provider: provider,
      tools: tools,
      system: system,
    ),
    InternetAddress.anyIPv4,
    config.port,
  );
  stdout.writeln(
    'Brain escuchando en el puerto ${server.port} '
    '(${config.environment}, modelo vía ${provider.name}, '
    'perfil ${hasProfile ? 'cargado' : 'sin cargar'})',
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
  provider.close();
  await toolServer.close();
  exit(0);
}

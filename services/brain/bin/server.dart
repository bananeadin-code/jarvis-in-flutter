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
  final spotifyAuth = config.hasSpotify
      ? SpotifyAuth(
          clientId: config.spotifyClientId!,
          redirectUri: config.spotifyRedirectUri,
          tokenFile: File(config.spotifyTokenFile),
        )
      : null;
  final spotifyClient = spotifyAuth == null ? null : SpotifyClient(spotifyAuth);
  late final ToolRegistry tools;
  final serverTools = [
    if (spotifyClient != null) ...SpotifyTools(spotifyClient).tools,
    ...RoutineTools(
      RoutineStore(File(config.routinesFile)),
      knows: (name) => tools[name] != null,
    ).tools,
  ];
  tools = ToolRegistry([
    ...deviceTools.all,
    for (final tool in serverTools) tool.definition,
  ]);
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
      serverTools: {
        for (final tool in serverTools) tool.definition.name: tool.run,
      },
      spotify: spotifyAuth,
      system: system,
    ),
    InternetAddress.anyIPv4,
    config.port,
  );
  stdout.writeln(
    'Brain escuchando en el puerto ${server.port} '
    '(${config.environment}, modelo vía ${provider.name}, '
    'perfil ${hasProfile ? 'cargado' : 'sin cargar'}, '
    'Spotify ${spotifyAuth == null
        ? 'sin configurar'
        : spotifyAuth.linked
        ? 'vinculado'
        : 'sin vincular'})',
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
  spotifyClient?.close();
  spotifyAuth?.close();
  await toolServer.close();
  exit(0);
}

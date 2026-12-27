import 'package:shelf/shelf.dart';
import 'package:shelf_router/shelf_router.dart';

import 'assistant/persona.dart';
import 'auth/device_registry.dart';
import 'http/auth_middleware.dart';
import 'http/conversation_socket.dart';
import 'http/device_routes.dart';
import 'http/health.dart';
import 'http/middleware.dart';
import 'llm/model_provider.dart';
import 'tools/tool_registry.dart';

Handler buildApp({
  required DeviceRegistry registry,
  String? adminToken,
  ModelProvider? provider,
  String system = jarvisPersona,
  ToolRegistry? tools,
}) {
  final authenticated = const Pipeline().addMiddleware(requireDevice(registry));
  final admin = const Pipeline()
      .addMiddleware(requireAdmin(adminToken))
      .addHandler(adminRouter(registry).call);

  final router = Router()
    ..get('/health', healthHandler)
    ..post('/pair', pairHandler(registry))
    ..get('/me', authenticated.addHandler(meHandler))
    ..mount('/admin/', admin);

  if (provider != null) {
    router.get(
      '/ws',
      authenticated.addHandler(
        conversationSocket(
          provider: provider,
          system: system,
          tools: tools ?? deviceTools,
        ),
      ),
    );
  }

  return const Pipeline()
      .addMiddleware(structuredLogs())
      .addMiddleware(errorBoundary())
      .addHandler(router.call);
}

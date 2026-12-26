import 'package:shelf/shelf.dart';
import 'package:shelf_router/shelf_router.dart';

import 'auth/device_registry.dart';
import 'http/auth_middleware.dart';
import 'http/device_routes.dart';
import 'http/health.dart';
import 'http/middleware.dart';

Handler buildApp({required DeviceRegistry registry, String? adminToken}) {
  final authenticated = const Pipeline().addMiddleware(requireDevice(registry));
  final admin = const Pipeline()
      .addMiddleware(requireAdmin(adminToken))
      .addHandler(adminRouter(registry).call);

  final router = Router()
    ..get('/health', healthHandler)
    ..post('/pair', pairHandler(registry))
    ..get('/me', authenticated.addHandler(meHandler))
    ..mount('/admin/', admin);

  return const Pipeline()
      .addMiddleware(structuredLogs())
      .addMiddleware(errorBoundary())
      .addHandler(router.call);
}

import 'package:shelf/shelf.dart';
import 'package:shelf_router/shelf_router.dart';

import 'http/health.dart';
import 'http/middleware.dart';

Handler buildApp() {
  final router = Router()..get('/health', healthHandler);
  return const Pipeline()
      .addMiddleware(structuredLogs())
      .addMiddleware(errorBoundary())
      .addHandler(router.call);
}

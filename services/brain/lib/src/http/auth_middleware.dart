import 'package:shelf/shelf.dart';

import '../auth/device_registry.dart';
import '../auth/secrets.dart';
import 'json.dart';

const _deviceKey = 'jarvis.device';

String? bearerToken(Request request) {
  final header = request.headers['authorization'];
  if (header == null || !header.startsWith('Bearer ')) {
    return null;
  }
  final token = header.substring('Bearer '.length).trim();
  return token.isEmpty ? null : token;
}

Middleware requireDevice(DeviceRegistry registry) {
  return (Handler inner) {
    return (Request request) {
      final token = bearerToken(request);
      final device = token == null ? null : registry.authenticate(token);
      if (device == null) {
        return jsonError(401, 'unauthorized');
      }
      return inner(request.change(context: {_deviceKey: device}));
    };
  };
}

Device deviceOf(Request request) => request.context[_deviceKey]! as Device;

Middleware requireAdmin(String? adminToken) {
  return (Handler inner) {
    return (Request request) {
      if (adminToken == null || adminToken.isEmpty) {
        return jsonError(404, 'not_found');
      }
      final token = bearerToken(request);
      if (token == null || !constantTimeEquals(token, adminToken)) {
        return jsonError(403, 'forbidden');
      }
      return inner(request);
    };
  };
}

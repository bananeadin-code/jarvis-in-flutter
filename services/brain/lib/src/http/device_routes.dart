import 'package:shelf/shelf.dart';
import 'package:shelf_router/shelf_router.dart';

import '../auth/device_registry.dart';
import 'auth_middleware.dart';
import 'json.dart';

Handler pairHandler(DeviceRegistry registry) {
  return (Request request) async {
    final body = await readJsonObject(request);
    final code = body?['code'];
    final name = body?['deviceName'];
    if (code is! String ||
        name is! String ||
        name.trim().isEmpty ||
        name.length > 64) {
      return jsonError(400, 'invalid_request');
    }
    final result = registry.pair(code, name.trim());
    if (result == null) {
      return jsonError(401, 'invalid_code');
    }
    return jsonResponse(201, {
      'device': result.device.toPublicJson(),
      'token': result.token,
    });
  };
}

Response meHandler(Request request) {
  return jsonResponse(200, {'device': deviceOf(request).toPublicJson()});
}

Router adminRouter(DeviceRegistry registry) {
  return Router()
    ..post('/pairing-codes', (Request request) {
      return jsonResponse(201, {
        'code': registry.createPairingCode(),
        'expiresInSeconds': registry.codeTtl.inSeconds,
      });
    })
    ..get('/devices', (Request request) {
      return jsonResponse(200, {
        'devices': [
          for (final device in registry.devices) device.toPublicJson(),
        ],
      });
    })
    ..delete('/devices/<id>', (Request request, String id) {
      return registry.revoke(id)
          ? Response(204)
          : jsonError(404, 'device_not_found');
    });
}

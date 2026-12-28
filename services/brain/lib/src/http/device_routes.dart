import 'package:shelf/shelf.dart';
import 'package:shelf_router/shelf_router.dart';

import '../auth/device_registry.dart';
import '../spotify/spotify_auth.dart';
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

Router adminRouter(DeviceRegistry registry, {SpotifyAuth? spotify}) {
  final router = Router()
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
  _spotifyRoutes(router, spotify);
  return router;
}

void _spotifyRoutes(Router router, SpotifyAuth? spotify) {
  router
    ..get('/spotify', (Request request) {
      return jsonResponse(200, {
        'configured': spotify != null,
        'linked': spotify?.linked ?? false,
      });
    })
    ..post('/spotify/login', (Request request) {
      if (spotify == null) {
        return jsonError(404, 'spotify_not_configured');
      }
      return jsonResponse(200, {
        'url': spotify.startLogin().toString(),
        'redirectUri': spotify.redirectUri,
      });
    })
    ..post('/spotify/callback', (Request request) async {
      if (spotify == null) {
        return jsonError(404, 'spotify_not_configured');
      }
      final body = await readJsonObject(request);
      final code = body?['code'];
      final state = body?['state'];
      if (code is! String || state is! String) {
        return jsonError(400, 'invalid_request');
      }
      try {
        await spotify.finishLogin(code: code, state: state);
      } on SpotifyAuthException catch (error) {
        return jsonError(400, error.code);
      }
      return jsonResponse(200, {'linked': true});
    })
    ..delete('/spotify', (Request request) {
      if (spotify == null) {
        return jsonError(404, 'spotify_not_configured');
      }
      spotify.unlink();
      return Response(204);
    });
}

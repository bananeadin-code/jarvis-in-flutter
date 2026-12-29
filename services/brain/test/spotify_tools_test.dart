import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:jarvis_brain/jarvis_brain.dart';
import 'package:test/test.dart';

class FakeSpotify {
  final calls = <String>[];
  final bodies = <String, Object?>{};
  var devices = <Map<String, Object?>>[
    {
      'id': 'tel',
      'name': 'Galaxy A53',
      'type': 'Smartphone',
      'is_active': false,
    },
    {
      'id': 'coche',
      'name': 'Mazda 3',
      'type': 'Automobile',
      'is_active': false,
    },
  ];
  var playing = true;
  Map<String, Object?> search = const {};

  Future<http.Response> handle(http.Request request) async {
    final path = request.url.path.replaceFirst('/v1', '');
    final query = request.url.queryParameters;
    calls.add('${request.method} $path${query.isEmpty ? '' : ' $query'}');
    if (request.body.isNotEmpty) {
      bodies['${request.method} $path'] = jsonDecode(request.body);
    }
    return switch ('${request.method} $path') {
      'GET /me/player/devices' => _json({'devices': devices}),
      'GET /me/playlists' => _json({
        'items': [
          {
            'name': 'Gym 2025',
            'uri': 'spotify:playlist:gym',
            'items': {'total': 40},
          },
          {
            'name': 'Para manejar',
            'uri': 'spotify:playlist:manejar',
            'items': {'total': 12},
          },
        ],
        'next': null,
      }),
      'GET /search' => _json(search),
      'GET /me/tracks' => _json({
        'items': [
          {
            'track': {'uri': 'spotify:track:a'},
          },
          {
            'track': {'uri': 'spotify:track:b'},
          },
        ],
      }),
      'GET /me/player' =>
        playing
            ? _json({
                'is_playing': true,
                'shuffle_state': true,
                'repeat_state': 'context',
                'device': {'name': 'Galaxy A53'},
                'item': {
                  'name': 'Bohemian Rhapsody',
                  'artists': [
                    {'name': 'Queen'},
                  ],
                  'album': {'name': 'A Night at the Opera'},
                },
              })
            : _json({'is_playing': false}),
      'GET /me/player/currently-playing' => _json({
        'item': {
          'name': 'Bohemian Rhapsody',
          'uri': 'spotify:track:bohemian',
          'artists': [
            {'name': 'Queen'},
          ],
        },
      }),
      _ => http.Response('', 204),
    };
  }

  static http.Response _json(Object body) => http.Response(
    jsonEncode(body),
    200,
    headers: {'content-type': 'application/json; charset=utf-8'},
  );
}

class FakeContext implements ServerToolContext {
  FakeContext(this.onPhone);

  final Map<String, Object?> Function(String name, Map<String, Object?> input)
  onPhone;
  final calls = <String>[];

  @override
  bool needsApproval(String name, Map<String, Object?> input) => false;

  @override
  Future<Map<String, Object?>> call(
    String name,
    Map<String, Object?> input,
  ) async {
    calls.add('$name $input');
    return onPhone(name, input);
  }
}

void main() {
  late Directory home;
  late FakeSpotify spotify;
  late SpotifyTools tools;

  setUp(() {
    home = Directory.systemTemp.createTempSync('jarvis-spotify-');
    File('${home.path}/spotify.json').writeAsStringSync(
      jsonEncode(
        SpotifyTokens(
          accessToken: 'acceso',
          refreshToken: 'renovar',
          expiresAt: DateTime.now().add(const Duration(hours: 1)),
          scope: '',
        ).toJson(),
      ),
    );
    spotify = FakeSpotify();
    final auth = SpotifyAuth(
      clientId: 'cliente',
      redirectUri: 'http://127.0.0.1:8888/callback',
      tokenFile: File('${home.path}/spotify.json'),
    );
    tools = SpotifyTools(
      SpotifyClient(auth, client: MockClient(spotify.handle)),
      sleep: (_) async {},
    );
  });

  tearDown(() => home.deleteSync(recursive: true));

  test('una playlist propia se encuentra por nombre y se comprueba', () async {
    final result = await tools.play({'tipo': 'playlist', 'busqueda': 'gym'});

    expect(result, {
      'ok': true,
      'reproduciendo': 'Gym 2025',
      'origen': 'tu biblioteca',
      'dispositivo': 'Galaxy A53',
      'sonando': true,
      'cancion': 'Bohemian Rhapsody',
      'artista': 'Queen',
    });
    expect(spotify.bodies['PUT /me/player/play'], {
      'context_uri': 'spotify:playlist:gym',
    });
    expect(spotify.calls, contains('PUT /me/player/play {device_id: tel}'));
    expect(
      spotify.calls.where((call) => call.startsWith('GET /search')),
      isEmpty,
    );
  });

  test('si no es propia la busca en todo Spotify', () async {
    spotify.search = {
      'playlists': {
        'items': [
          null,
          {'name': 'Jazz para estudiar', 'uri': 'spotify:playlist:jazz'},
        ],
      },
    };

    final result = await tools.play({
      'tipo': 'playlist',
      'busqueda': 'jazz para estudiar',
    });

    expect(result['origen'], 'búsqueda en Spotify');
    expect(spotify.bodies['PUT /me/player/play'], {
      'context_uri': 'spotify:playlist:jazz',
    });
  });

  test('una canción se busca con su artista y se reproduce sola', () async {
    spotify.search = {
      'tracks': {
        'items': [
          {
            'name': 'Bohemian Rhapsody',
            'uri': 'spotify:track:bohemian',
            'artists': [
              {'name': 'Queen'},
            ],
          },
        ],
      },
    };

    final result = await tools.play({
      'tipo': 'cancion',
      'busqueda': 'Bohemian Rhapsody',
      'artista': 'Queen',
      'dispositivo': 'mazda',
    });

    expect(
      spotify.calls,
      contains(
        'GET /search {q: track:Bohemian Rhapsody artist:Queen, type: track, '
        'limit: 5}',
      ),
    );
    expect(spotify.bodies['PUT /me/player/play'], {
      'uris': ['spotify:track:bohemian'],
    });
    expect(result['dispositivo'], 'Mazda 3');
    expect(result['reproduciendo'], 'Bohemian Rhapsody de Queen');
  });

  test('Me gusta reproduce las canciones guardadas en aleatorio', () async {
    await tools.play({'tipo': 'me_gusta', 'aleatorio': true});

    expect(spotify.bodies['PUT /me/player/play'], {
      'uris': ['spotify:track:a', 'spotify:track:b'],
    });
    expect(
      spotify.calls,
      contains('PUT /me/player/shuffle {state: true, device_id: tel}'),
    );
  });

  test('nunca dice que suena si Spotify no empezó', () async {
    spotify.playing = false;

    final result = await tools.play({'tipo': 'playlist', 'busqueda': 'gym'});

    expect(result['ok'], isFalse);
    expect(result['sonando'], isFalse);
    expect(result['aviso'], contains('No le digas'));
  });

  test('sin dispositivos abre Spotify en el teléfono y espera', () async {
    final phoneDevices = spotify.devices;
    spotify.devices = [];
    final context = FakeContext((name, input) {
      spotify.devices = phoneDevices;
      return {'abierta': true, 'app': 'Spotify'};
    });

    final result = await tools.play({
      'tipo': 'playlist',
      'busqueda': 'gym',
    }, context);

    expect(context.calls, ['app_open {nombre: Spotify}']);
    expect(result['sonando'], isTrue);
    expect(result['dispositivo'], 'Galaxy A53');
  });

  test('si Spotify nunca aparece lo explica y no reproduce nada', () async {
    spotify.devices = [];
    final context = FakeContext((name, input) => {'abierta': true});

    await expectLater(
      tools.play({'tipo': 'playlist', 'busqueda': 'gym'}, context),
      throwsA(
        isA<SpotifyException>().having(
          (error) => error.message,
          'message',
          contains('No uses media_play_search'),
        ),
      ),
    );
    expect(
      spotify.calls.where((call) => call == 'GET /me/player/devices'),
      hasLength(11),
    );
    expect(
      spotify.calls.where((call) => call.startsWith('PUT /me/player/play')),
      isEmpty,
    );
  });

  test('si no encuentra nada lo dice sin reproducir', () async {
    spotify.search = {
      'tracks': {'items': <Object?>[]},
    };

    final result = await tools.play({'tipo': 'cancion', 'busqueda': 'xyz'});

    expect(result['ok'], isFalse);
    expect(result['mensaje'], contains('xyz'));
  });

  test('me gusta guarda la canción actual con la biblioteca nueva', () async {
    final result = await tools.like({});

    expect(
      spotify.calls,
      contains('PUT /me/library {uris: spotify:track:bohemian}'),
    );
    expect(result, {
      'ok': true,
      'guardada': 'Bohemian Rhapsody',
      'artista': 'Queen',
    });
  });

  test('cola, modos, dispositivos, transferencia y estado', () async {
    spotify.search = {
      'tracks': {
        'items': [
          {
            'name': 'Under Pressure',
            'uri': 'spotify:track:under',
            'artists': [
              {'name': 'Queen'},
            ],
          },
        ],
      },
    };

    expect(
      (await tools.queue({'busqueda': 'Under Pressure'}))['encolada'],
      'Under Pressure',
    );
    expect(
      spotify.calls,
      contains('POST /me/player/queue {uri: spotify:track:under}'),
    );

    await tools.mode({'aleatorio': false, 'repetir': 'cancion'});
    expect(spotify.calls, contains('PUT /me/player/shuffle {state: false}'));
    expect(spotify.calls, contains('PUT /me/player/repeat {state: track}'));

    expect((await tools.devices({}))['dispositivos'], hasLength(2));

    await tools.transfer({'dispositivo': 'mazda'});
    expect(spotify.bodies['PUT /me/player'], {
      'device_ids': ['coche'],
      'play': true,
    });

    expect(await tools.status({}), {
      'sonando': true,
      'cancion': 'Bohemian Rhapsody',
      'artista': 'Queen',
      'album': 'A Night at the Opera',
      'dispositivo': 'Galaxy A53',
      'aleatorio': true,
      'repetir': 'lista',
    });
  });

  test('las playlists se listan con su número de canciones', () async {
    expect(await tools.playlists({}), {
      'total': 2,
      'playlists': [
        {'nombre': 'Gym 2025', 'canciones': 40},
        {'nombre': 'Para manejar', 'canciones': 12},
      ],
    });
  });

  test('rechaza tipos y modos desconocidos', () async {
    await expectLater(
      tools.play({'tipo': 'podcast', 'busqueda': 'x'}),
      throwsA(isA<FormatException>()),
    );
    await expectLater(tools.mode({}), throwsA(isA<FormatException>()));
  });

  test('todas las herramientas de Spotify son libres y de esquema cerrado', () {
    for (final tool in tools.tools) {
      expect(
        tool.definition.risk,
        RiskLevel.free,
        reason: tool.definition.name,
      );
      expect(tool.definition.inputSchema['additionalProperties'], isFalse);
      expect(tool.definition.name, startsWith('spotify_'));
    }
    expect(tools.tools, hasLength(8));
  });
}

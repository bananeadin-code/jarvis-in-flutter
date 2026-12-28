import '../tools/server_tools.dart';
import '../tools/tool_registry.dart';
import 'spotify_client.dart';

typedef Sleep = Future<void> Function(Duration duration);

const _deviceSchema = {
  'type': 'string',
  'maxLength': 80,
  'description':
      'Nombre del dispositivo de Spotify Connect, como el coche, una bocina '
      'o la computadora. Sin él se usa el que esté activo o el teléfono.',
};

const _playDefinition = ToolDefinition(
  name: 'spotify_play',
  description:
      'Reproduce música en Spotify con la cuenta del usuario. Usa '
      'tipo playlist para sus listas: primero busca en su biblioteca por '
      'nombre y, si no la encuentra, en todo Spotify. me_gusta reproduce sus '
      'canciones que le gustan. Pon en busqueda solo el nombre, sin palabras '
      'como «playlist» o «canción», y el artista aparte. La respuesta dice si '
      'de verdad empezó a sonar y qué suena; nunca digas que suena si sonando '
      'es false. Si Spotify no está abierto, la herramienta lo abre sola en '
      'el teléfono y espera a que aparezca. Para Spotify usa siempre esta '
      'herramienta; si falla, explícale al usuario el motivo y nunca '
      'recurras a media_play_search.',
  risk: RiskLevel.free,
  inputSchema: {
    'type': 'object',
    'properties': {
      'tipo': {
        'type': 'string',
        'enum': ['cancion', 'artista', 'album', 'playlist', 'me_gusta'],
      },
      'busqueda': {
        'type': 'string',
        'maxLength': 200,
        'description': 'El nombre; no hace falta con me_gusta.',
      },
      'artista': {'type': 'string', 'maxLength': 100},
      'aleatorio': {
        'type': 'boolean',
        'description': 'Activa o quita el modo aleatorio al empezar.',
      },
      'dispositivo': _deviceSchema,
    },
    'required': ['tipo'],
    'additionalProperties': false,
  },
);

const _playlistsDefinition = ToolDefinition(
  name: 'spotify_playlists',
  description:
      'Lista las playlists de la biblioteca de Spotify del usuario, las suyas '
      'y las que sigue, con cuántas canciones tienen.',
  risk: RiskLevel.free,
);

const _queueDefinition = ToolDefinition(
  name: 'spotify_queue',
  description:
      'Busca una canción en Spotify y la pone en la cola, después de la que '
      'suena ahora.',
  risk: RiskLevel.free,
  inputSchema: {
    'type': 'object',
    'properties': {
      'busqueda': {'type': 'string', 'maxLength': 200},
      'artista': {'type': 'string', 'maxLength': 100},
    },
    'required': ['busqueda'],
    'additionalProperties': false,
  },
);

const _likeDefinition = ToolDefinition(
  name: 'spotify_like',
  description:
      'Guarda en Me gusta la canción que está sonando en Spotify, cuando el '
      'usuario dice que le gusta o pide guardarla.',
  risk: RiskLevel.free,
);

const _modeDefinition = ToolDefinition(
  name: 'spotify_mode',
  description:
      'Activa o quita el modo aleatorio y cambia la repetición en Spotify: '
      'cancion repite la canción actual, lista repite la playlist o el álbum.',
  risk: RiskLevel.free,
  inputSchema: {
    'type': 'object',
    'properties': {
      'aleatorio': {'type': 'boolean'},
      'repetir': {
        'type': 'string',
        'enum': ['desactivado', 'cancion', 'lista'],
      },
    },
    'additionalProperties': false,
  },
);

const _devicesDefinition = ToolDefinition(
  name: 'spotify_devices',
  description:
      'Lista los dispositivos donde Spotify puede sonar ahora mismo, como el '
      'teléfono, el coche, bocinas o la computadora, y cuál está activo.',
  risk: RiskLevel.free,
);

const _transferDefinition = ToolDefinition(
  name: 'spotify_transfer',
  description:
      'Pasa la música que suena en Spotify a otro dispositivo, por ejemplo '
      '«ponla en la bocina» o «pásala al coche».',
  risk: RiskLevel.free,
  inputSchema: {
    'type': 'object',
    'properties': {'dispositivo': _deviceSchema},
    'required': ['dispositivo'],
    'additionalProperties': false,
  },
);

const _statusDefinition = ToolDefinition(
  name: 'spotify_status',
  description:
      'Dice qué suena en Spotify, en qué dispositivo, y si están activos el '
      'aleatorio y la repetición.',
  risk: RiskLevel.free,
);

class SpotifyTools {
  SpotifyTools(
    this._api, {
    this.settle = const Duration(milliseconds: 1500),
    this.wakeInterval = const Duration(seconds: 1),
    this.wakeAttempts = 10,
    Sleep? sleep,
  }) : _sleep = sleep ?? Future<void>.delayed;

  static const types = {'cancion', 'artista', 'album', 'playlist', 'me_gusta'};
  static const _repeat = {
    'desactivado': 'off',
    'cancion': 'track',
    'lista': 'context',
  };
  static const _maxPlaylistPages = 4;
  static const _silent =
      'Spotify recibió la orden pero no está sonando. No le digas al usuario '
      'que ya suena.';

  final SpotifyClient _api;
  final Duration settle;
  final Duration wakeInterval;
  final int wakeAttempts;
  final Sleep _sleep;

  List<ServerTool> get tools => [
    ServerTool(definition: _playDefinition, run: play),
    ServerTool(definition: _playlistsDefinition, run: playlists),
    ServerTool(definition: _queueDefinition, run: queue),
    ServerTool(definition: _likeDefinition, run: like),
    ServerTool(definition: _modeDefinition, run: mode),
    ServerTool(definition: _devicesDefinition, run: devices),
    ServerTool(definition: _transferDefinition, run: transfer),
    ServerTool(definition: _statusDefinition, run: status),
  ];

  Future<Map<String, Object?>> play(
    Map<String, Object?> input, [
    ServerToolContext? context,
  ]) async {
    final type = input['tipo'];
    if (type is! String || !types.contains(type)) {
      throw FormatException('Tipo no válido: $type');
    }
    final query = _optionalText(input, 'busqueda', 200);
    final artist = _optionalText(input, 'artista', 100);
    final shuffle = input['aleatorio'];
    if (shuffle != null && shuffle is! bool) {
      throw FormatException('Valor de aleatorio no válido: $shuffle');
    }
    if (type != 'me_gusta' && query == null) {
      throw const FormatException('Falta busqueda.');
    }
    final device = await _device(
      _optionalText(input, 'dispositivo', 80),
      context,
    );
    final target = await _target(type, query, artist);
    if (target == null) {
      return {
        'ok': false,
        'mensaje': type == 'me_gusta'
            ? 'No hay canciones en Me gusta.'
            : 'No encontré nada en Spotify para «$query».',
      };
    }
    await _api.put(
      '/me/player/play',
      query: {'device_id': device.id},
      body: target.body,
    );
    if (shuffle is bool) {
      await _api.put(
        '/me/player/shuffle',
        query: {'state': '$shuffle', 'device_id': device.id},
      );
    }
    final now = await _confirmPlaying();
    return {
      'ok': now.playing,
      'reproduciendo': target.label,
      'origen': ?target.origin,
      'dispositivo': device.name,
      'sonando': now.playing,
      'cancion': ?now.track,
      'artista': ?now.artist,
      if (!now.playing) 'aviso': _silent,
    };
  }

  Future<Map<String, Object?>> playlists(
    Map<String, Object?> input, [
    ServerToolContext? context,
  ]) async {
    final mine = await _ownPlaylists();
    return {
      'total': mine.length,
      'playlists': [
        for (final playlist in mine.take(50))
          {'nombre': playlist['name'], 'canciones': ?_trackCount(playlist)},
      ],
    };
  }

  Future<Map<String, Object?>> queue(
    Map<String, Object?> input, [
    ServerToolContext? context,
  ]) async {
    final query = _optionalText(input, 'busqueda', 200);
    if (query == null) {
      throw const FormatException('Falta busqueda.');
    }
    final track = await _searchTrack(
      query,
      _optionalText(input, 'artista', 100),
    );
    if (track == null) {
      return {
        'ok': false,
        'mensaje': 'No encontré la canción «$query» en Spotify.',
      };
    }
    await _api.post(
      '/me/player/queue',
      query: {'uri': track['uri']! as String},
    );
    return {'ok': true, 'encolada': track['name'], 'artista': _artists(track)};
  }

  Future<Map<String, Object?>> like(
    Map<String, Object?> input, [
    ServerToolContext? context,
  ]) async {
    final current = await _api.get('/me/player/currently-playing');
    final item = current['item'];
    if (item is! Map<String, Object?> || item['uri'] is! String) {
      return {'ok': false, 'mensaje': 'No está sonando nada en Spotify.'};
    }
    await _api.put('/me/library', query: {'uris': item['uri']! as String});
    return {'ok': true, 'guardada': item['name'], 'artista': _artists(item)};
  }

  Future<Map<String, Object?>> mode(
    Map<String, Object?> input, [
    ServerToolContext? context,
  ]) async {
    final shuffle = input['aleatorio'];
    final repeat = input['repetir'];
    if (shuffle == null && repeat == null) {
      throw const FormatException('Falta aleatorio o repetir.');
    }
    if (shuffle != null && shuffle is! bool) {
      throw FormatException('Valor de aleatorio no válido: $shuffle');
    }
    if (repeat != null && !_repeat.containsKey(repeat)) {
      throw FormatException('Valor de repetir no válido: $repeat');
    }
    if (shuffle is bool) {
      await _api.put('/me/player/shuffle', query: {'state': '$shuffle'});
    }
    if (repeat is String) {
      await _api.put('/me/player/repeat', query: {'state': _repeat[repeat]!});
    }
    return {'ok': true, 'aleatorio': ?shuffle, 'repetir': ?repeat};
  }

  Future<Map<String, Object?>> devices(
    Map<String, Object?> input, [
    ServerToolContext? context,
  ]) async {
    final available = await _devices();
    return {
      'dispositivos': [
        for (final device in available)
          {'nombre': device.name, 'tipo': device.type, 'activo': device.active},
      ],
    };
  }

  Future<Map<String, Object?>> transfer(
    Map<String, Object?> input, [
    ServerToolContext? context,
  ]) async {
    final name = _optionalText(input, 'dispositivo', 80);
    if (name == null) {
      throw const FormatException('Falta dispositivo.');
    }
    final device = await _device(name, context);
    await _api.put(
      '/me/player',
      body: {
        'device_ids': [device.id],
        'play': true,
      },
    );
    return {'ok': true, 'dispositivo': device.name};
  }

  Future<Map<String, Object?>> status(
    Map<String, Object?> input, [
    ServerToolContext? context,
  ]) async {
    final state = await _api.get('/me/player');
    if (state.isEmpty) {
      return {
        'sonando': false,
        'mensaje': 'No hay nada reproduciéndose en Spotify.',
      };
    }
    final item = state['item'];
    final device = state['device'];
    final repeat = state['repeat_state'];
    return {
      'sonando': state['is_playing'] == true,
      if (item is Map<String, Object?>) ...{
        'cancion': item['name'],
        'artista': _artists(item),
        'album': ?(item['album'] as Map<String, Object?>?)?['name'],
      },
      if (device is Map<String, Object?>) 'dispositivo': device['name'],
      'aleatorio': state['shuffle_state'] == true,
      'repetir': switch (repeat) {
        'track' => 'cancion',
        'context' => 'lista',
        _ => 'desactivado',
      },
    };
  }

  Future<_Target?> _target(String type, String? query, String? artist) async {
    switch (type) {
      case 'me_gusta':
        final saved = await _api.get('/me/tracks', {'limit': '50'});
        final uris = [
          for (final entry in _items(saved))
            if (entry['track'] case {'uri': final String uri}) uri,
        ];
        return uris.isEmpty
            ? null
            : _Target({'uris': uris}, 'Tus canciones que te gustan');
      case 'playlist':
        final own = _bestMatch(await _ownPlaylists(), query!);
        if (own != null) {
          return _Target(
            {'context_uri': own['uri']},
            own['name']! as String,
            origin: 'tu biblioteca',
          );
        }
        final found = await _search('playlist', query);
        return found == null
            ? null
            : _Target(
                {'context_uri': found['uri']},
                found['name']! as String,
                origin: 'búsqueda en Spotify',
              );
      case 'album':
        final found = await _search(
          'album',
          artist == null ? query! : '$query artist:$artist',
        );
        return found == null
            ? null
            : _Target({
                'context_uri': found['uri'],
              }, '${found['name']} de ${_artists(found)}');
      case 'artista':
        final found = await _search('artist', query!);
        return found == null
            ? null
            : _Target({'context_uri': found['uri']}, found['name']! as String);
      default:
        final track = await _searchTrack(query!, artist);
        return track == null
            ? null
            : _Target({
                'uris': [track['uri']],
              }, '${track['name']} de ${_artists(track)}');
    }
  }

  Future<Map<String, Object?>?> _searchTrack(String query, String? artist) =>
      _search('track', artist == null ? query : 'track:$query artist:$artist');

  Future<Map<String, Object?>?> _search(String type, String query) async {
    final result = await _api.get('/search', {
      'q': query,
      'type': type,
      'limit': '5',
    });
    final section = result['${type}s'];
    if (section is! Map<String, Object?>) {
      return null;
    }
    for (final item in _items(section)) {
      if (item['uri'] is String && item['name'] is String) {
        return item;
      }
    }
    return null;
  }

  Future<List<Map<String, Object?>>> _ownPlaylists() async {
    final found = <Map<String, Object?>>[];
    for (var page = 0; page < _maxPlaylistPages; page++) {
      final result = await _api.get('/me/playlists', {
        'limit': '50',
        'offset': '${page * 50}',
      });
      final items = [
        for (final item in _items(result))
          if (item['uri'] is String && item['name'] is String) item,
      ];
      found.addAll(items);
      if (result['next'] == null || items.isEmpty) {
        break;
      }
    }
    return found;
  }

  Future<List<_Device>> _devices() async {
    final result = await _api.get('/me/player/devices');
    final raw = result['devices'];
    return [
      if (raw is List)
        for (final device in raw.whereType<Map<String, Object?>>())
          if (device['id'] is String && device['is_restricted'] != true)
            _Device(
              device['id']! as String,
              device['name'] as String? ?? 'Sin nombre',
              device['type'] as String? ?? 'Desconocido',
              device['is_active'] == true,
            ),
    ];
  }

  Future<List<_Device>> _wake(ServerToolContext? context) async {
    var available = await _devices();
    if (available.isNotEmpty || context == null) {
      return available;
    }
    try {
      final opened = await context.phone('app_open', {'nombre': 'Spotify'});
      if (opened['abierta'] != true) {
        return available;
      }
    } on ServerToolException {
      return available;
    }
    for (var attempt = 0; attempt < wakeAttempts; attempt++) {
      await _sleep(wakeInterval);
      available = await _devices();
      if (available.isNotEmpty) {
        break;
      }
    }
    return available;
  }

  Future<_Device> _device(String? name, ServerToolContext? context) async {
    final available = await _wake(context);
    if (available.isEmpty) {
      throw const SpotifyException(
        'no_device',
        'Spotify no apareció como dispositivo ni después de abrirlo en el '
            'teléfono. No uses media_play_search como alternativa: pídele al '
            'usuario que abra Spotify y reproduzca cualquier canción un '
            'momento, y después vuelve a intentarlo.',
      );
    }
    if (name != null) {
      final wanted = normalize(name);
      for (final device in available) {
        if (normalize(device.name).contains(wanted)) {
          return device;
        }
      }
      throw SpotifyException(
        'no_device',
        'No encontré el dispositivo «$name». Disponibles: '
            '${available.map((device) => device.name).join(', ')}.',
      );
    }
    for (final device in available) {
      if (device.active) {
        return device;
      }
    }
    for (final device in available) {
      if (device.type == 'Smartphone') {
        return device;
      }
    }
    return available.first;
  }

  Future<({bool playing, String? track, String? artist})>
  _confirmPlaying() async {
    var state = const <String, Object?>{};
    for (var attempt = 0; attempt < 2; attempt++) {
      await _sleep(settle);
      state = await _api.get('/me/player');
      if (state['is_playing'] == true) {
        break;
      }
    }
    final item = state['item'];
    return (
      playing: state['is_playing'] == true,
      track: item is Map<String, Object?> ? item['name'] as String? : null,
      artist: item is Map<String, Object?> ? _artists(item) : null,
    );
  }

  static Map<String, Object?>? _bestMatch(
    List<Map<String, Object?>> playlists,
    String query,
  ) {
    final wanted = normalize(query);
    final words = wanted.split(' ');
    for (final playlist in playlists) {
      if (normalize(playlist['name']! as String) == wanted) {
        return playlist;
      }
    }
    for (final playlist in playlists) {
      final name = normalize(playlist['name']! as String).split(' ');
      if (words.every(name.contains)) {
        return playlist;
      }
    }
    return null;
  }

  static int? _trackCount(Map<String, Object?> playlist) {
    final items = playlist['items'] ?? playlist['tracks'];
    return items is Map<String, Object?> ? items['total'] as int? : null;
  }

  static List<Map<String, Object?>> _items(Map<String, Object?> page) {
    final items = page['items'];
    return items is List
        ? items.whereType<Map<String, Object?>>().toList()
        : const [];
  }

  static String? _artists(Map<String, Object?> item) {
    final artists = item['artists'];
    if (artists is! List) {
      return null;
    }
    final names = [
      for (final artist in artists.whereType<Map<String, Object?>>())
        if (artist['name'] is String) artist['name']! as String,
    ];
    return names.isEmpty ? null : names.join(', ');
  }

  static String? _optionalText(
    Map<String, Object?> input,
    String key,
    int maxLength,
  ) {
    final value = input[key];
    if (value == null) {
      return null;
    }
    if (value is! String || value.length > maxLength) {
      throw FormatException('Valor de $key no válido: $value');
    }
    final trimmed = value.trim();
    return trimmed.isEmpty ? null : trimmed;
  }

  static String normalize(String text) {
    const accents = {
      'á': 'a',
      'é': 'e',
      'í': 'i',
      'ó': 'o',
      'ú': 'u',
      'ü': 'u',
      'ñ': 'n',
    };
    return text
        .toLowerCase()
        .split('')
        .map((char) => accents[char] ?? char)
        .join()
        .replaceAll(RegExp(r'[^a-z0-9 ]'), ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
  }
}

class _Target {
  const _Target(this.body, this.label, {this.origin});

  final Map<String, Object?> body;
  final String label;
  final String? origin;
}

class _Device {
  const _Device(this.id, this.name, this.type, this.active);

  final String id;
  final String name;
  final String type;
  final bool active;
}

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jarvis_in_flutter/features/tools/device_api.g.dart';
import 'package:jarvis_in_flutter/features/tools/phone_tools.dart';
import 'package:jarvis_in_flutter/features/tools/system_api.g.dart';

class FakeDeviceApi extends Fake implements DeviceHostApi {
  final calls = <String>[];
  var policyAccess = true;
  var clockInstalled = true;
  var launchWorks = true;
  var apps = [
    LaunchableApp(label: 'WhatsApp', packageName: 'com.whatsapp'),
    LaunchableApp(label: 'Cámara', packageName: 'com.camera'),
    LaunchableApp(label: 'Google', packageName: 'com.google'),
    LaunchableApp(label: 'Google Maps', packageName: 'com.maps'),
    LaunchableApp(label: 'Google Fotos', packageName: 'com.photos'),
  ];

  @override
  Future<DeviceStatus> status() async => DeviceStatus(
    battery: 81,
    charging: false,
    torch: true,
    ringer: RingerMode.vibrate,
    dnd: DndMode.priority,
    policyAccess: policyAccess,
    brightness: 55,
    brightnessMax: 255,
    autoBrightness: false,
    wifi: true,
    bluetooth: true,
    network: ActiveNetwork.wifi,
    audioOutputs: ['Galaxy Buds'],
    background: true,
  );

  final volumes = {AudioStream.ring: 7, AudioStream.alarm: 15};

  @override
  Future<StreamVolume> streamVolume(AudioStream stream) async =>
      StreamVolume(level: volumes[stream] ?? 0, max: 15);

  @override
  Future<StreamVolume> setStreamVolume(AudioStream stream, int level) async {
    if (!policyAccess) {
      throw PlatformException(code: 'no_policy');
    }
    calls.add('volume ${stream.name} $level');
    volumes[stream] = level;
    return StreamVolume(level: level, max: 15);
  }

  @override
  Future<void> setTorch(bool enabled) async {
    if (calls.contains('busy')) {
      throw PlatformException(code: 'torch_busy', message: 'En uso.');
    }
    calls.add('torch $enabled');
  }

  @override
  Future<bool> hasPolicyAccess() async => policyAccess;

  @override
  Future<void> setDnd(DndMode mode) async => calls.add('dnd ${mode.name}');

  @override
  Future<void> setRinger(RingerMode mode) async {
    if (!policyAccess) {
      throw PlatformException(code: 'no_policy');
    }
    calls.add('ringer ${mode.name}');
  }

  @override
  Future<bool> setAlarm(
    int hour,
    int minute,
    String? label,
    List<int> days,
  ) async {
    calls.add('alarm $hour:$minute $label $days');
    return clockInstalled;
  }

  @override
  Future<bool> setTimer(int seconds, String? label) async {
    calls.add('timer $seconds $label');
    return clockInstalled;
  }

  @override
  Future<List<LaunchableApp>> launchableApps() async => apps;

  @override
  Future<bool> openApp(String packageName) async {
    calls.add('open $packageName');
    return launchWorks;
  }

  @override
  Future<bool> playFromSearch(
    String query,
    MediaFocus focus,
    String? artist,
    String? packageName,
  ) async {
    calls.add('play $query ${focus.name} $artist $packageName');
    return launchWorks;
  }

  @override
  Future<bool> navigate(String destination, String mode) async {
    calls.add('navigate $destination $mode');
    return launchWorks;
  }
}

class FakeSystemApi extends Fake implements SystemHostApi {
  var granted = true;
  final calls = <String>[];

  @override
  Future<ShizukuState> shizukuState() async =>
      ShizukuState(installed: true, running: granted, granted: granted);

  @override
  Future<int> setBrightness(int level) async {
    calls.add('brightness $level');
    return 0;
  }

  @override
  Future<int> setAutoBrightness(bool enabled) async {
    calls.add('auto $enabled');
    return 0;
  }

  @override
  Future<int> lockScreen() async {
    calls.add('lock');
    return 0;
  }
}

void main() {
  late FakeDeviceApi device;
  late FakeSystemApi system;
  late PhoneTools tools;
  late bool sounding;

  setUp(() {
    sounding = true;
    device = FakeDeviceApi();
    system = FakeSystemApi();
    tools = PhoneTools(
      device,
      system,
      isPlaying: () async => sounding,
      lockDelay: const Duration(milliseconds: 10),
      playCheckDelay: Duration.zero,
    );
  });

  test('el estado del teléfono usa nombres en español', () async {
    expect(await tools.status({}), {
      'bateria': 81,
      'cargando': false,
      'linterna': true,
      'sonido': 'vibrar',
      'noMolestar': 'prioridad',
      'brillo': 50,
      'brilloAutomatico': false,
      'wifi': true,
      'bluetooth': true,
      'redActiva': 'wifi',
      'audioConectado': ['Galaxy Buds'],
      'segundoPlano': true,
    });
  });

  test('el volumen por tipo se consulta y se cambia en porcentaje', () async {
    expect(await tools.volume({'tipo': 'timbre'}), {
      'tipo': 'timbre',
      'porcentaje': 47,
      'nivel': 7,
      'maximo': 15,
    });
    expect(
      (await tools.volume({'tipo': 'alarma', 'porcentaje': 20}))['nivel'],
      3,
    );
    expect(device.calls, ['volume alarm 3']);

    device.policyAccess = false;
    expect(
      (await tools.volume({'tipo': 'timbre', 'porcentaje': 0}))['acceso'],
      isFalse,
    );
    await expectLater(
      tools.volume({'tipo': 'musica'}),
      throwsA(isA<FormatException>()),
    );
  });

  test('el brillo sigue una curva y vuelve al mismo porcentaje', () {
    for (final percent in [0, 10, 25, 50, 75, 100]) {
      final level = PhoneTools.levelFromPercent(percent, 255);
      expect(
        PhoneTools.percentFromLevel(level, 255),
        closeTo(percent, percent == 0 ? 10 : 1),
      );
    }
    expect(PhoneTools.levelFromPercent(100, 4095), 4095);
    expect(PhoneTools.levelFromPercent(50, 255), lessThan(128));
  });

  test('la linterna informa si la cámara está ocupada', () async {
    expect(await tools.flashlight({'encender': true}), {
      'ok': true,
      'linterna': true,
    });
    device.calls.add('busy');
    expect((await tools.flashlight({'encender': false}))['ok'], isFalse);
    await expectLater(
      tools.flashlight({'encender': 'si'}),
      throwsA(isA<FormatException>()),
    );
  });

  test('No molestar y el sonido piden acceso cuando falta', () async {
    await tools.doNotDisturb({'modo': 'silencio_total'});
    await tools.ringer({'modo': 'vibrar'});
    expect(device.calls, ['dnd total', 'ringer vibrate']);

    device.policyAccess = false;
    expect(
      (await tools.doNotDisturb({'modo': 'desactivado'}))['mensaje'],
      contains('Acceso a No molestar'),
    );
    expect((await tools.ringer({'modo': 'silencio'}))['acceso'], isFalse);
    await expectLater(
      tools.ringer({'modo': 'mudo'}),
      throwsA(isA<FormatException>()),
    );
  });

  test('las alarmas convierten los días y validan la hora', () async {
    expect(
      await tools.alarm({
        'hora': 7,
        'minuto': 5,
        'etiqueta': 'Gimnasio',
        'dias': ['lunes', 'miércoles', 'lunes'],
      }),
      {
        'ok': true,
        'hora': '07:05',
        'dias': ['lunes', 'miércoles'],
      },
    );
    expect(device.calls.last, 'alarm 7:5 Gimnasio [2, 4]');
    await expectLater(
      tools.alarm({'hora': 24, 'minuto': 0}),
      throwsA(isA<FormatException>()),
    );
    await expectLater(
      tools.alarm({
        'hora': 8,
        'minuto': 0,
        'dias': ['feriado'],
      }),
      throwsA(isA<FormatException>()),
    );
  });

  test('temporizador sin app de reloj lo explica', () async {
    expect(await tools.timer({'segundos': 300}), {'ok': true, 'segundos': 300});
    device.clockInstalled = false;
    expect((await tools.timer({'segundos': 60}))['ok'], isFalse);
    await expectLater(
      tools.timer({'segundos': 0}),
      throwsA(isA<FormatException>()),
    );
  });

  test('abrir apps: exacta, sin acentos, ambigua y desconocida', () async {
    expect(await tools.openApp({'nombre': 'whatsapp'}), {
      'abierta': true,
      'app': 'WhatsApp',
    });
    expect((await tools.openApp({'nombre': 'camara'}))['app'], 'Cámara');
    expect((await tools.openApp({'nombre': 'Google'}))['app'], 'Google');
    expect(device.calls, [
      'open com.whatsapp',
      'open com.camera',
      'open com.google',
    ]);

    final ambiguous = await tools.openApp({'nombre': 'goo'});
    expect(ambiguous['abierta'], isFalse);
    expect(ambiguous['opciones'], ['Google', 'Google Maps', 'Google Fotos']);
    expect((await tools.openApp({'nombre': 'Netflix'}))['abierta'], isFalse);
  });

  test('reproducir por búsqueda elige la app pedida', () async {
    await tools.playSearch({'busqueda': ' Daft Punk ', 'app': 'spotify'});
    await tools.playSearch({'busqueda': 'lo-fi'});
    expect(device.calls, [
      'play Daft Punk any null com.spotify.music',
      'play lo-fi any null null',
    ]);
    device.launchWorks = false;
    expect(
      (await tools.playSearch({
        'busqueda': 'x',
        'app': 'youtube_music',
      }))['mensaje'],
      contains('no está instalada'),
    );
  });

  test('el tipo dice a la app si busca playlist, artista o canción', () async {
    expect(
      await tools.playSearch({
        'busqueda': 'Gym',
        'tipo': 'playlist',
        'artista': 'Queen',
        'app': 'spotify',
      }),
      {
        'ok': true,
        'busqueda': 'Gym',
        'tipo': 'playlist',
        'app': 'spotify',
        'sonando': true,
      },
    );
    final song = await tools.playSearch({
      'busqueda': 'Bohemian Rhapsody',
      'tipo': 'cancion',
      'artista': ' Queen ',
    });
    await tools.playSearch({'busqueda': 'Queen', 'tipo': 'artista'});
    expect(song['artista'], 'Queen');
    expect(device.calls, [
      'play Gym playlist null com.spotify.music',
      'play Bohemian Rhapsody song Queen null',
      'play Queen artist null null',
    ]);
    await expectLater(
      tools.playSearch({'busqueda': 'x', 'tipo': 'podcast'}),
      throwsA(isA<FormatException>()),
    );
  });

  test('si la app de música no empieza a sonar lo avisa', () async {
    sounding = false;

    final result = await tools.playSearch({
      'busqueda': 'lo-fi',
      'app': 'youtube_music',
    });

    expect(result['ok'], isTrue);
    expect(result['sonando'], isFalse);
    expect(result['aviso'], contains('No le digas'));
  });

  test('navegar traduce el modo de viaje', () async {
    await tools.navigate({'destino': 'Zócalo', 'modo': 'caminando'});
    await tools.navigate({'destino': 'casa'});
    expect(device.calls, ['navigate Zócalo w', 'navigate casa d']);
    await expectLater(
      tools.navigate({'destino': 'casa', 'modo': 'avion'}),
      throwsA(isA<FormatException>()),
    );
  });

  test('el brillo necesita Shizuku y aplica nivel o automático', () async {
    expect(await tools.brightness({'porcentaje': 100}), {
      'ok': true,
      'brillo': 100,
      'automatico': false,
    });
    await tools.brightness({'automatico': true});
    expect(system.calls, ['brightness 255', 'auto true']);

    system.granted = false;
    expect((await tools.brightness({'porcentaje': 30}))['shizuku'], isFalse);
    await expectLater(tools.brightness({}), throwsA(isA<FormatException>()));
  });

  test('bloquear responde primero y bloquea después', () async {
    expect((await tools.lockScreen({}))['programado'], isTrue);
    expect(system.calls, isEmpty);
    await Future<void>.delayed(const Duration(milliseconds: 30));
    expect(system.calls, ['lock']);
  });
}

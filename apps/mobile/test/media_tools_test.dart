import 'package:flutter_test/flutter_test.dart';
import 'package:jarvis_in_flutter/features/tools/media_api.g.dart';
import 'package:jarvis_in_flutter/features/tools/media_tools.dart';

class FakeMediaApi extends Fake implements MediaHostApi {
  final sent = <MediaCommand>[];
  var level = 5;
  var playing = false;

  @override
  Future<void> send(MediaCommand command) async {
    sent.add(command);
    playing = command != MediaCommand.pause;
  }

  @override
  Future<bool> isPlaying() async => playing;

  @override
  Future<VolumeState> volume() async => VolumeState(level: level, max: 15);

  @override
  Future<VolumeState> setVolume(int level) async {
    this.level = level;
    return volume();
  }
}

void main() {
  late FakeMediaApi api;
  late MediaTools tools;

  setUp(() {
    api = FakeMediaApi();
    tools = MediaTools(api, settle: Duration.zero);
  });

  test('traduce la acción y devuelve si suena música', () async {
    final result = await tools.control({'accion': 'pausar'});

    expect(api.sent, [MediaCommand.pause]);
    expect(result, {'accion': 'pausar', 'sonando': false});
  });

  test('rechaza una acción desconocida sin tocar el reproductor', () async {
    await expectLater(
      tools.control({'accion': 'borrar'}),
      throwsA(isA<FormatException>()),
    );
    expect(api.sent, isEmpty);
  });

  test('consulta el volumen sin cambiarlo', () async {
    expect(await tools.volume({}), {
      'porcentaje': 33,
      'nivel': 5,
      'maximo': 15,
    });
  });

  test('convierte el porcentaje a la escala del teléfono', () async {
    final result = await tools.volume({'porcentaje': 60});

    expect(api.level, 9);
    expect(result['porcentaje'], 60);
  });

  test('rechaza un porcentaje fuera de rango', () async {
    await expectLater(
      tools.volume({'porcentaje': 150}),
      throwsA(isA<FormatException>()),
    );
    expect(api.level, 5);
  });
}

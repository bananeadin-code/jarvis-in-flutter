import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jarvis_in_flutter/features/voice/speaker_api.g.dart';
import 'package:jarvis_in_flutter/features/voice/voice_enrollment.dart';
import 'package:jarvis_in_flutter/features/voice/voice_enrollment_screen.dart';
import 'package:material_ui/material_ui.dart';

class FakeSpeakerApi extends Fake implements SpeakerHostApi {
  var enrolled = false;
  var takes = 0;
  var cancelled = 0;
  var permission = true;
  var testScore = 0.72;

  @override
  Future<SpeakerState> state() async =>
      SpeakerState(enrolled: enrolled, takes: takes, minTakes: 3, maxTakes: 5);

  @override
  Future<TakeResult> recordTake() async {
    if (!permission) {
      throw PlatformException(code: 'no_permission', message: 'Sin permiso');
    }
    takes++;
    return TakeResult(
      accepted: true,
      takes: takes,
      message: 'Bien. Otra vez.',
      similarity: takes > 1 ? 0.8 : null,
    );
  }

  @override
  Future<EnrollmentResult> finishEnrollment() async {
    enrolled = true;
    takes = 0;
    return EnrollmentResult(consistency: 0.85);
  }

  @override
  Future<void> cancelEnrollment() async {
    cancelled++;
    takes = 0;
  }

  @override
  Future<void> deleteProfile() async {
    enrolled = false;
    takes = 0;
  }

  @override
  Future<double> testVoice() async => testScore;

  @override
  Future<double?> modelCheck() async => 0.9991;
}

void main() {
  late FakeSpeakerApi api;
  late ProviderContainer container;
  late int permissionRequests;

  setUp(() {
    api = FakeSpeakerApi();
    permissionRequests = 0;
    container = ProviderContainer(
      overrides: [
        speakerApiProvider.overrideWithValue(api),
        microphonePermissionProvider.overrideWithValue(
          () async => permissionRequests++,
        ),
      ],
    );
  });

  tearDown(() => container.dispose());

  Future<VoiceEnrollmentController> ready() async {
    container.listen(voiceEnrollmentProvider, (_, _) {});
    final controller = container.read(voiceEnrollmentProvider.notifier);
    await Future<void>.delayed(Duration.zero);
    await controller.refresh();
    return controller;
  }

  test('cuenta las grabaciones y solo deja terminar con el mínimo', () async {
    final controller = await ready();
    expect(container.read(voiceEnrollmentProvider).minTakes, 3);
    await controller.recordTake();
    await controller.recordTake();
    var state = container.read(voiceEnrollmentProvider);
    expect(state.takes, 2);
    expect(state.similarity, 0.8);
    expect(state.canFinish, isFalse);
    await controller.recordTake();
    expect(container.read(voiceEnrollmentProvider).canFinish, isTrue);
    await controller.finish();
    state = container.read(voiceEnrollmentProvider);
    expect(state.enrolled, isTrue);
    expect(state.takes, 0);
    expect(state.consistency, 0.85);
    expect(state.message, 'Tu voz ha quedado registrada.');
  });

  test('pide el permiso de micrófono si falta', () async {
    api.permission = false;
    final controller = await ready();
    await controller.recordTake();
    final state = container.read(voiceEnrollmentProvider);
    expect(permissionRequests, 1);
    expect(state.takes, 0);
    expect(state.busy, isFalse);
    expect(state.message, contains('permiso de micrófono'));
  });

  test('prueba la voz, comprueba el modelo y borra la huella', () async {
    api.enrolled = true;
    final controller = await ready();
    await controller.testVoice();
    expect(container.read(voiceEnrollmentProvider).testScore, 0.72);
    await controller.checkModel();
    expect(container.read(voiceEnrollmentProvider).modelScore, 0.9991);
    await controller.delete();
    final state = container.read(voiceEnrollmentProvider);
    expect(state.enrolled, isFalse);
    expect(state.testScore, isNull);
  });

  test('descarta las grabaciones pendientes al cerrar la pantalla', () async {
    await ready();
    container.dispose();
    await Future<void>.delayed(Duration.zero);
    expect(api.cancelled, 1);
    container = ProviderContainer();
  });

  test('clasifica el parecido con la voz registrada', () {
    expect(matchFor(0.75), VoiceMatch.recognized);
    expect(matchFor(0.5), VoiceMatch.recognized);
    expect(matchFor(0.4), VoiceMatch.doubtful);
    expect(matchFor(0.1), VoiceMatch.unknown);
  });

  testWidgets('la pantalla graba y activa Terminar con el mínimo', (
    tester,
  ) async {
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(home: VoiceEnrollmentScreen()),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Grabaciones: 0 de 3'), findsOneWidget);
    final finish = find.byKey(const Key('enrollment-finish'));
    expect(tester.widget<FilledButton>(finish).onPressed, isNull);
    for (var i = 0; i < 3; i++) {
      await tester.tap(find.byKey(const Key('enrollment-record')));
      await tester.pumpAndSettle();
    }
    expect(find.text('Grabaciones: 3 de 3'), findsOneWidget);
    expect(tester.widget<FilledButton>(finish).onPressed, isNotNull);
    await tester.tap(finish);
    await tester.pumpAndSettle();
    expect(find.text('Tu voz está registrada'), findsOneWidget);
    expect(find.byKey(const Key('enrollment-consistency')), findsOneWidget);
  });
}

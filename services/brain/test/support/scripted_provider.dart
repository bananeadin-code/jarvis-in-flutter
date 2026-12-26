import 'package:jarvis_brain/jarvis_brain.dart';

class ScriptedProvider implements ModelProvider {
  ScriptedProvider(this.reply);

  final Stream<ModelEvent> Function(ModelRequest request) reply;
  final requests = <ModelRequest>[];

  @override
  String get name => 'guion';

  @override
  bool get isAvailable => true;

  @override
  Stream<ModelEvent> stream(ModelRequest request) {
    requests.add(request);
    return reply(request);
  }

  @override
  void close() {}
}

ModelTurn textTurn(String text, {String stopReason = 'end_turn'}) {
  return ModelTurn(
    provider: 'guion',
    model: 'modelo-de-prueba',
    content: [
      {'type': 'text', 'text': text},
    ],
    stopReason: stopReason,
    usage: const ModelUsage(),
  );
}

Stream<ModelEvent> answer(String text) async* {
  yield TextDelta(text);
  yield TurnCompleted(textTurn(text));
}

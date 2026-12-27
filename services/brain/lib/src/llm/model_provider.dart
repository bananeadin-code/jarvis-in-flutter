import '../tools/tool_executor.dart';

class ModelRequest {
  const ModelRequest({
    required this.system,
    required this.messages,
    this.tools = const [],
    this.runTool,
  });

  final String system;
  final List<Map<String, Object?>> messages;
  final List<Map<String, Object?>> tools;
  final ToolExecutor? runTool;

  ModelRequest withToolExecutor(ToolExecutor? runTool) => ModelRequest(
    system: system,
    messages: messages,
    tools: tools,
    runTool: runTool,
  );
}

class ModelUsage {
  const ModelUsage({
    this.inputTokens = 0,
    this.outputTokens = 0,
    this.cacheReadInputTokens = 0,
    this.cacheCreationInputTokens = 0,
  });

  final int inputTokens;
  final int outputTokens;
  final int cacheReadInputTokens;
  final int cacheCreationInputTokens;

  ModelUsage merge(Map<String, Object?> json) {
    return ModelUsage(
      inputTokens: _int(json['input_tokens']) ?? inputTokens,
      outputTokens: _int(json['output_tokens']) ?? outputTokens,
      cacheReadInputTokens:
          _int(json['cache_read_input_tokens']) ?? cacheReadInputTokens,
      cacheCreationInputTokens:
          _int(json['cache_creation_input_tokens']) ?? cacheCreationInputTokens,
    );
  }

  static int? _int(Object? value) => value is int ? value : null;
}

class ModelTurn {
  const ModelTurn({
    required this.provider,
    required this.model,
    required this.content,
    required this.stopReason,
    required this.usage,
    this.metadata = const {},
  });

  final String provider;
  final String model;
  final List<Map<String, Object?>> content;
  final String? stopReason;
  final ModelUsage usage;
  final Map<String, Object?> metadata;

  String get text => content
      .where((block) => block['type'] == 'text')
      .map((block) => block['text'])
      .whereType<String>()
      .join();

  List<Map<String, Object?>> get toolCalls =>
      content.where((block) => block['type'] == 'tool_use').toList();

  Map<String, Object?> toAssistantMessage() {
    return {'role': 'assistant', 'content': content};
  }
}

sealed class ModelEvent {
  const ModelEvent();
}

final class TextDelta extends ModelEvent {
  const TextDelta(this.text);

  final String text;
}

final class TurnCompleted extends ModelEvent {
  const TurnCompleted(this.turn);

  final ModelTurn turn;
}

abstract interface class ModelProvider {
  String get name;

  bool get isAvailable;

  Stream<ModelEvent> stream(ModelRequest request);

  void close();
}

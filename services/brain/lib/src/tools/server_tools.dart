import 'tool_registry.dart';

typedef ServerToolHandler = Future<Map<String, Object?>> Function(
  Map<String, Object?> input,
);

class ServerTool {
  const ServerTool({required this.definition, required this.run});

  final ToolDefinition definition;
  final ServerToolHandler run;
}

class ServerToolException implements Exception {
  const ServerToolException(this.message);

  final String message;

  @override
  String toString() => message;
}

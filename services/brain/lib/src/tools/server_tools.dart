import 'tool_registry.dart';

abstract interface class ServerToolContext {
  Future<Map<String, Object?>> phone(String name, Map<String, Object?> input);
}

typedef ServerToolHandler = Future<Map<String, Object?>> Function(
  Map<String, Object?> input,
  ServerToolContext context,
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

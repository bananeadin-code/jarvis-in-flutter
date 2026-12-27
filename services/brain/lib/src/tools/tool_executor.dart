class ToolOutcome {
  const ToolOutcome(this.content, {this.isError = false});

  final String content;
  final bool isError;
}

typedef ToolExecutor = Future<ToolOutcome> Function(
  String name,
  Map<String, Object?> input,
);

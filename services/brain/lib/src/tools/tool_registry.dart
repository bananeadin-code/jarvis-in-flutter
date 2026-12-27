enum RiskLevel { free, confirm, critical, forbidden }

class ToolDefinition {
  const ToolDefinition({
    required this.name,
    required this.description,
    required this.risk,
    this.inputSchema = const {
      'type': 'object',
      'properties': <String, Object?>{},
      'additionalProperties': false,
    },
  });

  final String name;
  final String description;
  final RiskLevel risk;
  final Map<String, Object?> inputSchema;

  Map<String, Object?> toApiTool() => {
    'name': name,
    'description': description,
    'input_schema': inputSchema,
  };

  Map<String, Object?> toMcpTool() => {
    'name': name,
    'description': description,
    'inputSchema': inputSchema,
  };
}

class ToolRegistry {
  ToolRegistry(Iterable<ToolDefinition> tools)
    : _tools = {for (final tool in tools) tool.name: tool};

  final Map<String, ToolDefinition> _tools;

  ToolDefinition? operator [](String name) => _tools[name];

  Iterable<ToolDefinition> get all => _tools.values;

  List<Map<String, Object?>> get apiTools => [
    for (final tool in _tools.values)
      if (tool.risk != RiskLevel.forbidden) tool.toApiTool(),
  ];

  List<Map<String, Object?>> get mcpTools => [
    for (final tool in _tools.values)
      if (tool.risk != RiskLevel.forbidden) tool.toMcpTool(),
  ];
}

final deviceTools = ToolRegistry(const [
  ToolDefinition(
    name: 'device_time',
    description:
        'Devuelve la fecha y la hora actuales del teléfono del usuario, '
        'con su zona horaria. Úsala cuando necesites saber qué hora o qué '
        'día es para el usuario.',
    risk: RiskLevel.free,
  ),
]);

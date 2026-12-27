import 'tool_registry.dart';

sealed class PolicyDecision {
  const PolicyDecision();
}

final class Allow extends PolicyDecision {
  const Allow();
}

final class Deny extends PolicyDecision {
  const Deny(this.reason);

  final String reason;
}

class PolicyEngine {
  const PolicyEngine();

  PolicyDecision decide(ToolDefinition? tool) {
    if (tool == null) {
      return const Deny('Esa herramienta no existe.');
    }
    return switch (tool.risk) {
      RiskLevel.free => const Allow(),
      RiskLevel.confirm || RiskLevel.critical => const Deny(
        'Esta acción necesita la confirmación del usuario, que todavía no '
        'está disponible.',
      ),
      RiskLevel.forbidden => const Deny('Esta acción no está permitida.'),
    };
  }
}

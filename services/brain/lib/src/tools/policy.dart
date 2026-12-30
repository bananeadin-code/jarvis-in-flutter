import 'package:jarvis_protocol/jarvis_protocol.dart';

import 'tool_registry.dart';

class TrustContext {
  const TrustContext({
    required this.now,
    this.verifiedAt,
    this.voice,
    this.voiceAt,
  });

  final DateTime now;
  final DateTime? verifiedAt;
  final VoiceCheck? voice;
  final DateTime? voiceAt;

  bool verifiedWithin(Duration window) {
    final at = verifiedAt;
    return at != null && now.difference(at) < window;
  }

  bool unknownVoiceWithin(Duration window) {
    final at = voiceAt;
    final check = voice;
    return check != null &&
        !check.owner &&
        at != null &&
        now.difference(at) < window;
  }
}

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

final class NeedsApproval extends PolicyDecision {
  const NeedsApproval(this.level);

  final ApprovalLevel level;
}

class PolicyEngine {
  const PolicyEngine({this.trustWindow = const Duration(minutes: 5)});

  final Duration trustWindow;

  PolicyDecision decide(
    ToolDefinition? tool,
    TrustContext trust, [
    Map<String, Object?> input = const {},
  ]) {
    if (tool == null) {
      return const Deny('Esa herramienta no existe.');
    }
    return switch (tool.riskOf(input)) {
      RiskLevel.free => const Allow(),
      RiskLevel.confirm => const NeedsApproval(ApprovalLevel.confirm),
      RiskLevel.critical => NeedsApproval(
        trust.verifiedWithin(trustWindow)
            ? ApprovalLevel.confirm
            : ApprovalLevel.strong,
      ),
      RiskLevel.forbidden => const Deny('Esta acción no está permitida.'),
    };
  }

  bool accepts(
    ApprovalLevel level,
    ConfirmResponse response, [
    TrustContext? trust,
  ]) {
    if (!response.approved) {
      return false;
    }
    if (response.method == ApprovalMethod.voice &&
        (trust?.unknownVoiceWithin(trustWindow) ?? false)) {
      return false;
    }
    return switch (level) {
      ApprovalLevel.confirm => response.method != null,
      ApprovalLevel.strong => response.method == ApprovalMethod.biometric,
    };
  }
}

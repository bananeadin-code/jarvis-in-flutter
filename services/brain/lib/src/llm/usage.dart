import 'dart:convert';
import 'dart:io';

import 'model_provider.dart';

class ModelPricing {
  const ModelPricing({
    required this.input,
    required this.output,
    required this.cacheRead,
  });

  final double input;
  final double output;
  final double cacheRead;

  double get cacheWrite => input * 1.25;
}

const modelPricing = {
  'claude-opus-5-5': ModelPricing(input: 4, output: 20, cacheRead: 0.20),
  'claude-sonnet-5-5': ModelPricing(input: 2, output: 10, cacheRead: 0.10),
  'claude-haiku-5-5': ModelPricing(input: 0.10, output: 0.50, cacheRead: 0.01),
};

double? estimateCostUsd(String model, ModelUsage usage) {
  final pricing = modelPricing[model];
  if (pricing == null) {
    return null;
  }
  final total =
      usage.inputTokens * pricing.input +
      usage.outputTokens * pricing.output +
      usage.cacheReadInputTokens * pricing.cacheRead +
      usage.cacheCreationInputTokens * pricing.cacheWrite;
  return total / 1000000;
}

void logUsage(ModelTurn turn, {StringSink? sink}) {
  (sink ?? stdout).writeln(
    jsonEncode({
      'time': DateTime.now().toUtc().toIso8601String(),
      'level': 'info',
      'event': 'model_usage',
      'provider': turn.provider,
      'model': turn.model,
      'stop_reason': turn.stopReason,
      'input_tokens': turn.usage.inputTokens,
      'output_tokens': turn.usage.outputTokens,
      'cache_read_input_tokens': turn.usage.cacheReadInputTokens,
      'cache_creation_input_tokens': turn.usage.cacheCreationInputTokens,
      'estimated_cost_usd': estimateCostUsd(turn.model, turn.usage),
      ...turn.metadata,
    }),
  );
}

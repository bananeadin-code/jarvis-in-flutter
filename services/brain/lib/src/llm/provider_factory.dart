import 'dart:io';

import '../config.dart';
import 'anthropic_api_provider.dart';
import 'claude_code_provider.dart';
import 'fallback_provider.dart';
import 'model_provider.dart';
import '../tools/mcp_server.dart';

ModelProvider buildModelProvider(Config config, {McpToolServer? toolServer}) {
  final apiKey = config.anthropicApiKey;
  final api = apiKey == null || apiKey.isEmpty
      ? null
      : AnthropicApiProvider(
          apiKey: apiKey,
          model: config.model,
          effort: config.effort,
        );

  if (config.provider == 'api') {
    if (api == null) {
      throw StateError('Falta la variable ANTHROPIC_API_KEY');
    }
    return api;
  }

  final token = config.claudeCodeOauthToken;
  if (token == null || token.isEmpty) {
    throw StateError('Falta la variable CLAUDE_CODE_OAUTH_TOKEN');
  }
  final base = '${config.jarvisHome}/claude-code';
  final work = Directory('$base/work')..createSync(recursive: true);
  final settings = Directory('$base/config')..createSync(recursive: true);

  final subscription = ClaudeCodeProvider(
    oauthToken: token,
    workingDirectory: work.path,
    configDirectory: settings.path,
    model: config.subscriptionModel ?? config.model,
    effort: config.effort,
    executable: config.claudeExecutable,
    maxUtilization: config.maxSubscriptionUtilization,
    toolServer: toolServer,
  );
  return api == null ? subscription : FallbackProvider(subscription, api);
}

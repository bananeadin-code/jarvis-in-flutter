import 'dart:async';

import 'package:shelf/shelf.dart';
import 'package:shelf_web_socket/shelf_web_socket.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

import '../assistant/conversation_session.dart';
import '../llm/model_provider.dart';
import 'auth_middleware.dart';
import '../tools/server_tools.dart';
import '../tools/tool_registry.dart';

Handler conversationSocket({
  required ModelProvider provider,
  required String system,
  required ToolRegistry tools,
  Map<String, ServerToolHandler> serverTools = const {},
}) {
  return (Request request) {
    final device = deviceOf(request);
    final upgrade = webSocketHandler((
      WebSocketChannel channel,
      String? subprotocol,
    ) {
      final session = ConversationSession(
        provider: provider,
        system: system,
        deviceName: device.name,
        tools: tools,
        serverTools: serverTools,
        send: channel.sink.add,
      );
      unawaited(session.run(channel.stream).whenComplete(channel.sink.close));
    }, pingInterval: const Duration(seconds: 20));
    return upgrade(request);
  };
}

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:jarvis_protocol/jarvis_protocol.dart';

import '../auth/secrets.dart';
import '../llm/model_provider.dart';
import '../llm/usage.dart';
import '../tools/policy.dart';
import '../tools/server_tools.dart';
import '../tools/tool_registry.dart';
import '../tools/tool_executor.dart';

class _Reply {
  _Reply(this.id);

  final String id;
  StreamIterator<ModelEvent>? iterator;
  final pendingTools = <Completer<ToolResult>>{};
  final pendingConfirms = <Completer<ConfirmResponse>>{};
  var toolCalls = 0;
  var cancelled = false;
}

class _PhoneBridge implements ServerToolContext {
  _PhoneBridge(this._session, this._reply);

  final ConversationSession _session;
  final _Reply _reply;

  @override
  bool needsApproval(String name, Map<String, Object?> input) =>
      _session._decide(name, input) is NeedsApproval;

  @override
  Future<Map<String, Object?>> call(String name, Map<String, Object?> input) =>
      _session._callTool(_reply, name, input);
}

class ConversationSession {
  ConversationSession({
    required this.provider,
    required this.system,
    required this.deviceName,
    required this._send,
    ToolRegistry? tools,
    this.serverTools = const {},
    this.policy = const PolicyEngine(),
    String? id,
    this.maxMessageLength = 4000,
    this.maxToolRounds = 5,
    this.maxToolCalls = 20,
    this.toolTimeout = const Duration(seconds: 15),
    this.confirmTimeout = const Duration(seconds: 90),
    this.serverToolTimeout = const Duration(seconds: 30),
    DateTime Function()? clock,
    StringSink? log,
  }) : tools = tools ?? ToolRegistry(const []),
       _clock = clock ?? DateTime.now,
       id = id ?? generateId(),
       _log = log ?? stdout;

  final ModelProvider provider;
  final String system;
  final String deviceName;
  final ToolRegistry tools;
  final Map<String, ServerToolHandler> serverTools;
  final PolicyEngine policy;
  final String id;
  final int maxMessageLength;
  final int maxToolRounds;
  final int maxToolCalls;
  final Duration toolTimeout;
  final Duration confirmTimeout;
  final Duration serverToolTimeout;
  final DateTime Function() _clock;
  final _pendingConfirms = <String, Completer<ConfirmResponse>>{};
  DateTime? _verifiedAt;
  VoiceCheck? _voice;
  DateTime? _voiceAt;
  final void Function(String frame) _send;
  final StringSink _log;
  final _history = <Map<String, Object?>>[];
  final _pendingTools = <String, Completer<ToolResult>>{};
  _Reply? _reply;
  var _closed = false;

  List<Map<String, Object?>> get history => List.unmodifiable(_history);

  Future<void> run(Stream<Object?> frames) async {
    _logEvent('session_started');
    _emit(SessionReady(sessionId: id, deviceName: deviceName));
    try {
      await for (final frame in frames) {
        _handle(frame);
      }
    } catch (error) {
      _logEvent('session_error', error.toString());
    } finally {
      _closed = true;
      final reply = _reply;
      if (reply != null) {
        await _abort(reply);
      }
      _logEvent('session_ended');
    }
  }

  void _handle(Object? frame) {
    final ClientMessage message;
    try {
      if (frame is! String) {
        throw const ProtocolException('Solo se aceptan mensajes de texto');
      }
      message = ClientMessage.decode(frame);
    } on ProtocolException catch (error) {
      _emit(
        ServerError(code: ErrorCodes.invalidMessage, message: error.message),
      );
      return;
    }
    switch (message) {
      case UserMessage(:final voice):
        if (voice != null) {
          _voice = voice;
          _voiceAt = _clock();
          _logEvent(
            'voice_check',
            '${voice.owner ? 'dueño' : 'desconocida'} '
                '${voice.score.toStringAsFixed(2)}',
          );
        }
        _startReply(message);
      case CancelReply(:final replyTo):
        unawaited(_cancel(replyTo));
      case ToolResult(:final callId):
        _pendingTools.remove(callId)?.complete(message);
      case ConfirmResponse(:final confirmId):
        _pendingConfirms.remove(confirmId)?.complete(message);
    }
  }

  void _startReply(UserMessage message) {
    if (_reply != null) {
      _error(message.id, ErrorCodes.busy, 'Jarvis todavía está respondiendo');
      return;
    }
    final content = message.text.trim();
    if (content.isEmpty) {
      _error(message.id, ErrorCodes.invalidMessage, 'El mensaje está vacío');
      return;
    }
    if (content.length > maxMessageLength) {
      _error(
        message.id,
        ErrorCodes.messageTooLong,
        'El mensaje supera $maxMessageLength caracteres',
      );
      return;
    }
    final reply = _Reply(message.id);
    _reply = reply;
    unawaited(_runReply(reply, content));
  }

  Future<void> _runReply(_Reply reply, String content) async {
    final snapshot = _history.length;
    _history.add({'role': 'user', 'content': content});
    final spoken = StringBuffer();
    try {
      for (var round = 0; round <= maxToolRounds; round++) {
        final turn = await _streamTurn(reply, spoken);
        if (reply.cancelled) {
          return;
        }
        if (turn == null) {
          throw StateError('El modelo terminó sin respuesta');
        }
        logUsage(turn, sink: _log);
        if (turn.stopReason == 'refusal') {
          _rollback(snapshot);
          _error(
            reply.id,
            ErrorCodes.refused,
            'Jarvis no puede responder a eso',
          );
          return;
        }
        _history.add(turn.toAssistantMessage());
        final calls = turn.toolCalls;
        if (turn.stopReason != 'tool_use' || calls.isEmpty) {
          if (spoken.isEmpty) {
            _rollback(snapshot);
            _error(
              reply.id,
              ErrorCodes.refused,
              'Jarvis no puede responder a eso',
            );
            return;
          }
          _emit(
            AssistantDone(
              replyTo: reply.id,
              text: spoken.toString(),
              provider: turn.provider,
              model: turn.model,
            ),
          );
          return;
        }
        final results = <Map<String, Object?>>[];
        for (final call in calls) {
          results.add(await _runTool(reply, call));
          if (reply.cancelled) {
            return;
          }
        }
        _history.add({'role': 'user', 'content': results});
      }
      throw StateError('Demasiadas rondas de herramientas');
    } catch (error) {
      if (reply.cancelled) {
        return;
      }
      _rollback(snapshot);
      _logEvent('reply_failed', error.toString());
      _error(
        reply.id,
        ErrorCodes.modelUnavailable,
        'No pude obtener respuesta del modelo',
      );
    } finally {
      if (_reply == reply) {
        _reply = null;
      }
    }
  }

  Future<ModelTurn?> _streamTurn(_Reply reply, StringBuffer spoken) async {
    final request = ModelRequest(
      system: system,
      messages: List.of(_history),
      tools: tools.apiTools,
      runTool: (name, input) => _execute(reply, name, input),
    );
    final iterator = StreamIterator(provider.stream(request));
    reply.iterator = iterator;
    var separated = spoken.isEmpty;
    while (await iterator.moveNext()) {
      switch (iterator.current) {
        case TextDelta(:final text):
          if (!separated) {
            separated = true;
            spoken.write(' ');
            _emit(AssistantDelta(replyTo: reply.id, text: ' '));
          }
          spoken.write(text);
          _emit(AssistantDelta(replyTo: reply.id, text: text));
        case TurnCompleted(:final turn):
          return turn;
      }
    }
    return null;
  }

  Future<Map<String, Object?>> _runTool(
    _Reply reply,
    Map<String, Object?> call,
  ) async {
    final rawInput = call['input'];
    final outcome = await _execute(
      reply,
      call['name']! as String,
      rawInput is Map<String, Object?> ? rawInput : const {},
    );
    return {
      'type': 'tool_result',
      'tool_use_id': call['id']! as String,
      'content': outcome.content,
      if (outcome.isError) 'is_error': true,
    };
  }

  Future<ToolOutcome> _execute(
    _Reply reply,
    String name,
    Map<String, Object?> input,
  ) async {
    if (reply.cancelled) {
      return const ToolOutcome('Respuesta cancelada.', isError: true);
    }
    reply.toolCalls++;
    final tool = tools[name];
    var decision = reply.toolCalls > maxToolCalls
        ? const Deny(
            'Se alcanzó el límite de herramientas para esta respuesta.',
          )
        : policy.decide(tool, _trust(), input);
    if (decision is NeedsApproval && tool != null) {
      decision = await _approve(reply, tool, input, decision.level);
    }
    _logEvent('tool_call', '$name: ${decision.runtimeType}');
    if (decision is Deny) {
      return ToolOutcome(decision.reason, isError: true);
    }
    final local = serverTools[name];
    if (local != null) {
      return _runLocal(reply, name, local, input);
    }
    return _requestPhone(reply, name, input);
  }

  Future<ToolOutcome> _requestPhone(
    _Reply reply,
    String name,
    Map<String, Object?> input,
  ) async {
    final requestId = generateId();
    final pending = Completer<ToolResult>();
    _pendingTools[requestId] = pending;
    reply.pendingTools.add(pending);
    _emit(
      ToolRequest(
        callId: requestId,
        replyTo: reply.id,
        name: name,
        input: input,
      ),
    );
    try {
      final result = await pending.future.timeout(toolTimeout);
      if (!result.ok) {
        return ToolOutcome(result.error!, isError: true);
      }
      return ToolOutcome(jsonEncode(result.output ?? const {}));
    } on TimeoutException {
      return const ToolOutcome(
        'El teléfono no respondió a tiempo.',
        isError: true,
      );
    } finally {
      _pendingTools.remove(requestId);
      reply.pendingTools.remove(pending);
    }
  }

  PolicyDecision _decide(String name, Map<String, Object?> input) {
    if (name.startsWith(routinePrefix)) {
      return const Deny('No permitido.');
    }
    return policy.decide(tools[name], _trust(), input);
  }

  TrustContext _trust() => TrustContext(
    now: _clock(),
    verifiedAt: _verifiedAt,
    voice: _voice,
    voiceAt: _voiceAt,
  );

  Future<Map<String, Object?>> _callTool(
    _Reply reply,
    String name,
    Map<String, Object?> input,
  ) async {
    if (reply.cancelled) {
      throw const ServerToolException('Respuesta cancelada.');
    }
    reply.toolCalls++;
    final decision = reply.toolCalls > maxToolCalls
        ? const Deny('Límite de herramientas.')
        : _decide(name, input);
    _logEvent('tool_call', '$name: ${decision.runtimeType} desde el Brain');
    if (decision is! Allow) {
      throw ServerToolException('El Brain no puede usar $name por su cuenta.');
    }
    final local = serverTools[name];
    final outcome = local != null
        ? await _runLocal(reply, name, local, input)
        : await _requestPhone(reply, name, input);
    if (outcome.isError) {
      throw ServerToolException(outcome.content);
    }
    final decoded = jsonDecode(outcome.content);
    return decoded is Map<String, Object?> ? decoded : const {};
  }

  Future<ToolOutcome> _runLocal(
    _Reply reply,
    String name,
    ServerToolHandler handler,
    Map<String, Object?> input,
  ) async {
    try {
      final output = await handler(
        input,
        _PhoneBridge(this, reply),
      ).timeout(serverToolTimeout);
      return ToolOutcome(jsonEncode(output));
    } on TimeoutException {
      return const ToolOutcome(
        'El servicio tardó demasiado en responder.',
        isError: true,
      );
    } on ServerToolException catch (error) {
      return ToolOutcome(error.message, isError: true);
    } on FormatException catch (error) {
      return ToolOutcome(error.message, isError: true);
    } on Exception catch (error) {
      _logEvent('server_tool_failed', '$name: $error');
      return const ToolOutcome(
        'La herramienta falló en el Brain.',
        isError: true,
      );
    }
  }

  Future<PolicyDecision> _approve(
    _Reply reply,
    ToolDefinition tool,
    Map<String, Object?> input,
    ApprovalLevel level,
  ) async {
    final confirmId = generateId();
    final pending = Completer<ConfirmResponse>();
    _pendingConfirms[confirmId] = pending;
    reply.pendingConfirms.add(pending);
    _emit(
      ConfirmRequest(
        confirmId: confirmId,
        replyTo: reply.id,
        name: tool.name,
        input: input,
        level: level,
        summary: tool.summary(input),
      ),
    );
    try {
      final response = await pending.future.timeout(confirmTimeout);
      final trust = _trust();
      if (!reply.cancelled &&
          response.approved &&
          response.method == ApprovalMethod.voice &&
          trust.unknownVoiceWithin(policy.trustWindow)) {
        _logEvent('tool_approval', '${tool.name}: voz no reconocida');
        return const Deny(
          'La voz que aprobó no es la del dueño del teléfono. La acción no se '
          'hizo; si de verdad la quiere, pídele que la confirme con el botón '
          'de la pantalla.',
        );
      }
      if (reply.cancelled || !policy.accepts(level, response, trust)) {
        _logEvent('tool_approval', '${tool.name}: rechazada');
        return const Deny(
          'El usuario no autorizó esta acción. No la intentes de nuevo '
          'salvo que te lo pida.',
        );
      }
      if (response.method == ApprovalMethod.biometric) {
        _verifiedAt = _clock();
      }
      _logEvent('tool_approval', '${tool.name}: ${response.method!.name}');
      return const Allow();
    } on TimeoutException {
      _logEvent('tool_approval', '${tool.name}: sin respuesta');
      return const Deny('El usuario no respondió a la confirmación.');
    } finally {
      _pendingConfirms.remove(confirmId);
      reply.pendingConfirms.remove(pending);
    }
  }

  Future<void> _cancel(String replyTo) async {
    final reply = _reply;
    if (reply == null || reply.id != replyTo) {
      return;
    }
    await _abort(reply);
    _error(replyTo, ErrorCodes.cancelled, 'Respuesta cancelada');
  }

  Future<void> _abort(_Reply reply) async {
    reply.cancelled = true;
    _reply = null;
    for (final pending in List.of(reply.pendingConfirms)) {
      if (!pending.isCompleted) {
        pending.complete(
          const ConfirmResponse(confirmId: 'cancelado', approved: false),
        );
      }
    }
    for (final pending in List.of(reply.pendingTools)) {
      if (!pending.isCompleted) {
        pending.complete(
          const ToolResult(callId: 'cancelado', error: 'Respuesta cancelada'),
        );
      }
    }
    await reply.iterator?.cancel();
    final lastUser = _history.lastIndexWhere(
      (message) => message['role'] == 'user' && message['content'] is String,
    );
    if (lastUser != -1) {
      _rollback(lastUser);
    }
  }

  void _rollback(int length) {
    if (_history.length > length) {
      _history.removeRange(length, _history.length);
    }
  }

  void _error(String? replyTo, String code, String message) {
    _emit(ServerError(replyTo: replyTo, code: code, message: message));
  }

  void _emit(ServerMessage message) {
    if (!_closed) {
      _send(message.encode());
    }
  }

  void _logEvent(String event, [String? detail]) {
    _log.writeln(
      jsonEncode({
        'time': DateTime.now().toUtc().toIso8601String(),
        'level': event.endsWith('error') || event.endsWith('failed')
            ? 'warn'
            : 'info',
        'event': event,
        'session': id,
        'device': deviceName,
        'detail': ?detail,
      }),
    );
  }
}

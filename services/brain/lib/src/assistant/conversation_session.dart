import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:jarvis_protocol/jarvis_protocol.dart';

import '../auth/secrets.dart';
import '../llm/model_provider.dart';
import '../llm/usage.dart';

class ConversationSession {
  ConversationSession({
    required this.provider,
    required this.system,
    required this.deviceName,
    required this._send,
    String? id,
    this.maxMessageLength = 4000,
    StringSink? log,
  }) : id = id ?? generateId(),
       _log = log ?? stdout;

  final ModelProvider provider;
  final String system;
  final String deviceName;
  final String id;
  final int maxMessageLength;
  final void Function(String frame) _send;
  final StringSink _log;
  final _history = <Map<String, Object?>>[];
  StreamSubscription<ModelEvent>? _reply;
  String? _replyId;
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
      _clearReply();
      await reply?.cancel();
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
      case UserMessage():
        _startReply(message);
      case CancelReply(:final replyTo):
        unawaited(_cancel(replyTo));
    }
  }

  void _startReply(UserMessage message) {
    if (_reply != null) {
      _emit(
        ServerError(
          replyTo: message.id,
          code: ErrorCodes.busy,
          message: 'Jarvis todavía está respondiendo',
        ),
      );
      return;
    }
    final content = message.text.trim();
    if (content.isEmpty) {
      _emit(
        ServerError(
          replyTo: message.id,
          code: ErrorCodes.invalidMessage,
          message: 'El mensaje está vacío',
        ),
      );
      return;
    }
    if (content.length > maxMessageLength) {
      _emit(
        ServerError(
          replyTo: message.id,
          code: ErrorCodes.messageTooLong,
          message: 'El mensaje supera $maxMessageLength caracteres',
        ),
      );
      return;
    }

    _history.add({'role': 'user', 'content': content});
    _replyId = message.id;
    final request = ModelRequest(system: system, messages: List.of(_history));
    _reply = provider
        .stream(request)
        .listen(
          (event) {
            switch (event) {
              case TextDelta(:final text):
                _emit(AssistantDelta(replyTo: message.id, text: text));
              case TurnCompleted(:final turn):
                _complete(message.id, turn);
            }
          },
          onError: (Object error) {
            _fail(message.id, error.toString());
          },
          onDone: () {
            if (_replyId == message.id) {
              _fail(message.id, 'El modelo terminó sin respuesta');
            }
          },
          cancelOnError: true,
        );
  }

  void _complete(String replyTo, ModelTurn turn) {
    _clearReply();
    logUsage(turn, sink: _log);
    if (turn.stopReason == 'refusal' || turn.text.isEmpty) {
      _history.removeLast();
      _emit(
        ServerError(
          replyTo: replyTo,
          code: ErrorCodes.refused,
          message: 'Jarvis no puede responder a eso',
        ),
      );
      return;
    }
    _history.add(turn.toAssistantMessage());
    _emit(
      AssistantDone(
        replyTo: replyTo,
        text: turn.text,
        provider: turn.provider,
        model: turn.model,
      ),
    );
  }

  void _fail(String replyTo, String detail) {
    _clearReply();
    _history.removeLast();
    _logEvent('reply_failed', detail);
    _emit(
      ServerError(
        replyTo: replyTo,
        code: ErrorCodes.modelUnavailable,
        message: 'No pude obtener respuesta del modelo',
      ),
    );
  }

  Future<void> _cancel(String replyTo) async {
    final reply = _reply;
    if (reply == null || _replyId != replyTo) {
      return;
    }
    _clearReply();
    _history.removeLast();
    await reply.cancel();
    _emit(
      ServerError(
        replyTo: replyTo,
        code: ErrorCodes.cancelled,
        message: 'Respuesta cancelada',
      ),
    );
  }

  void _clearReply() {
    _reply = null;
    _replyId = null;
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

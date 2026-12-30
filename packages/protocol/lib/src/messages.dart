import 'dart:convert';

const protocolVersion = 1;

class ProtocolException implements Exception {
  const ProtocolException(this.message);

  final String message;

  @override
  String toString() => 'ProtocolException: $message';
}

abstract final class ErrorCodes {
  static const invalidMessage = 'invalid_message';
  static const messageTooLong = 'message_too_long';
  static const busy = 'busy';
  static const cancelled = 'cancelled';
  static const refused = 'refused';
  static const modelUnavailable = 'model_unavailable';
}

Map<String, Object?> _decodeObject(String raw) {
  final Object? json;
  try {
    json = jsonDecode(raw);
  } on FormatException {
    throw const ProtocolException('El mensaje no es JSON válido');
  }
  if (json is! Map<String, Object?>) {
    throw const ProtocolException('El mensaje debe ser un objeto JSON');
  }
  return json;
}

String _string(Map<String, Object?> json, String key) {
  final value = json[key];
  if (value is String) {
    return value;
  }
  throw ProtocolException('Falta el campo "$key"');
}

Map<String, Object?>? _object(Map<String, Object?> json, String key) {
  final value = json[key];
  return value is Map<String, Object?> ? value : null;
}

T _enum<T extends Enum>(List<T> values, Object? name, String key) {
  for (final value in values) {
    if (value.name == name) {
      return value;
    }
  }
  throw ProtocolException('Valor inválido en "$key": $name');
}

enum ApprovalLevel { confirm, strong }

enum ApprovalMethod { button, voice, biometric }

sealed class ClientMessage {
  const ClientMessage();

  factory ClientMessage.decode(String raw) {
    final json = _decodeObject(raw);
    return switch (json['type']) {
      'user_message' => UserMessage(
        id: _string(json, 'id'),
        text: _string(json, 'text'),
        voice: switch (_object(json, 'voice')) {
          null => null,
          final voice => VoiceCheck.fromJson(voice),
        },
      ),
      'cancel' => CancelReply(replyTo: _string(json, 'replyTo')),
      'tool_result' => ToolResult(
        callId: _string(json, 'callId'),
        output: _object(json, 'output'),
        error: json['error'] as String?,
      ),
      'confirm_response' => ConfirmResponse(
        confirmId: _string(json, 'confirmId'),
        approved: json['approved'] == true,
        method: json['method'] == null
            ? null
            : _enum(ApprovalMethod.values, json['method'], 'method'),
      ),
      final type => throw ProtocolException('Tipo desconocido: $type'),
    };
  }

  Map<String, Object?> toJson();

  String encode() => jsonEncode(toJson());
}

final class VoiceCheck {
  const VoiceCheck({required this.owner, required this.score});

  factory VoiceCheck.fromJson(Map<String, Object?> json) {
    final owner = json['owner'];
    final score = json['score'];
    if (owner is! bool || score is! num) {
      throw const ProtocolException('Verificación de voz no válida');
    }
    return VoiceCheck(owner: owner, score: score.toDouble());
  }

  final bool owner;
  final double score;

  Map<String, Object?> toJson() => {'owner': owner, 'score': score};
}

final class UserMessage extends ClientMessage {
  const UserMessage({required this.id, required this.text, this.voice});

  final String id;
  final String text;
  final VoiceCheck? voice;

  @override
  Map<String, Object?> toJson() => {
    'type': 'user_message',
    'id': id,
    'text': text,
    'voice': ?voice?.toJson(),
  };
}

final class ToolResult extends ClientMessage {
  const ToolResult({required this.callId, this.output, this.error});

  final String callId;
  final Map<String, Object?>? output;
  final String? error;

  bool get ok => error == null;

  @override
  Map<String, Object?> toJson() => {
    'type': 'tool_result',
    'callId': callId,
    'output': ?output,
    'error': ?error,
  };
}

final class ConfirmResponse extends ClientMessage {
  const ConfirmResponse({
    required this.confirmId,
    required this.approved,
    this.method,
  });

  final String confirmId;
  final bool approved;
  final ApprovalMethod? method;

  @override
  Map<String, Object?> toJson() => {
    'type': 'confirm_response',
    'confirmId': confirmId,
    'approved': approved,
    'method': ?method?.name,
  };
}

final class CancelReply extends ClientMessage {
  const CancelReply({required this.replyTo});

  final String replyTo;

  @override
  Map<String, Object?> toJson() => {'type': 'cancel', 'replyTo': replyTo};
}

sealed class ServerMessage {
  const ServerMessage();

  factory ServerMessage.decode(String raw) {
    final json = _decodeObject(raw);
    return switch (json['type']) {
      'session_ready' => SessionReady(
        sessionId: _string(json, 'sessionId'),
        deviceName: _string(json, 'deviceName'),
        protocolVersion: json['protocolVersion'] as int? ?? 0,
      ),
      'assistant_delta' => AssistantDelta(
        replyTo: _string(json, 'replyTo'),
        text: _string(json, 'text'),
      ),
      'assistant_done' => AssistantDone(
        replyTo: _string(json, 'replyTo'),
        text: _string(json, 'text'),
        provider: _string(json, 'provider'),
        model: _string(json, 'model'),
      ),
      'tool_request' => ToolRequest(
        callId: _string(json, 'callId'),
        replyTo: _string(json, 'replyTo'),
        name: _string(json, 'name'),
        input: _object(json, 'input') ?? const {},
      ),
      'confirm_request' => ConfirmRequest(
        confirmId: _string(json, 'confirmId'),
        replyTo: _string(json, 'replyTo'),
        name: _string(json, 'name'),
        input: _object(json, 'input') ?? const {},
        level: _enum(ApprovalLevel.values, json['level'], 'level'),
        summary: _string(json, 'summary'),
      ),
      'error' => ServerError(
        replyTo: json['replyTo'] as String?,
        code: _string(json, 'code'),
        message: _string(json, 'message'),
      ),
      final type => throw ProtocolException('Tipo desconocido: $type'),
    };
  }

  Map<String, Object?> toJson();

  String encode() => jsonEncode(toJson());
}

final class SessionReady extends ServerMessage {
  const SessionReady({
    required this.sessionId,
    required this.deviceName,
    this.protocolVersion = 1,
  });

  final String sessionId;
  final String deviceName;
  final int protocolVersion;

  @override
  Map<String, Object?> toJson() => {
    'type': 'session_ready',
    'sessionId': sessionId,
    'deviceName': deviceName,
    'protocolVersion': protocolVersion,
  };
}

final class AssistantDelta extends ServerMessage {
  const AssistantDelta({required this.replyTo, required this.text});

  final String replyTo;
  final String text;

  @override
  Map<String, Object?> toJson() => {
    'type': 'assistant_delta',
    'replyTo': replyTo,
    'text': text,
  };
}

final class AssistantDone extends ServerMessage {
  const AssistantDone({
    required this.replyTo,
    required this.text,
    required this.provider,
    required this.model,
  });

  final String replyTo;
  final String text;
  final String provider;
  final String model;

  @override
  Map<String, Object?> toJson() => {
    'type': 'assistant_done',
    'replyTo': replyTo,
    'text': text,
    'provider': provider,
    'model': model,
  };
}

final class ToolRequest extends ServerMessage {
  const ToolRequest({
    required this.callId,
    required this.replyTo,
    required this.name,
    required this.input,
  });

  final String callId;
  final String replyTo;
  final String name;
  final Map<String, Object?> input;

  @override
  Map<String, Object?> toJson() => {
    'type': 'tool_request',
    'callId': callId,
    'replyTo': replyTo,
    'name': name,
    'input': input,
  };
}

final class ConfirmRequest extends ServerMessage {
  const ConfirmRequest({
    required this.confirmId,
    required this.replyTo,
    required this.name,
    required this.input,
    required this.level,
    required this.summary,
  });

  final String confirmId;
  final String replyTo;
  final String name;
  final Map<String, Object?> input;
  final ApprovalLevel level;
  final String summary;

  @override
  Map<String, Object?> toJson() => {
    'type': 'confirm_request',
    'confirmId': confirmId,
    'replyTo': replyTo,
    'name': name,
    'input': input,
    'level': level.name,
    'summary': summary,
  };
}

final class ServerError extends ServerMessage {
  const ServerError({this.replyTo, required this.code, required this.message});

  final String? replyTo;
  final String code;
  final String message;

  @override
  Map<String, Object?> toJson() => {
    'type': 'error',
    'replyTo': ?replyTo,
    'code': code,
    'message': message,
  };
}

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:jarvis_protocol/jarvis_protocol.dart';

import '../tools/device_tools.dart';

import '../assist/assist_session.dart';
import '../confirmation/confirmation.dart';
import '../pairing/credentials_controller.dart';
import '../voice/speaker_verification.dart';
import 'brain_link.dart';

enum LinkStatus { connecting, online, offline }

enum Speaker { user, jarvis, notice }

class ChatEntry {
  const ChatEntry({
    required this.id,
    required this.speaker,
    required this.text,
    this.streaming = false,
  });

  final String id;
  final Speaker speaker;
  final String text;
  final bool streaming;

  ChatEntry copyWith({String? text, bool? streaming}) {
    return ChatEntry(
      id: id,
      speaker: speaker,
      text: text ?? this.text,
      streaming: streaming ?? this.streaming,
    );
  }
}

class ConversationState {
  const ConversationState({
    this.status = LinkStatus.connecting,
    this.entries = const [],
    this.pendingId,
    this.confirmation,
  });

  final LinkStatus status;
  final List<ChatEntry> entries;
  final String? pendingId;
  final PendingConfirmation? confirmation;

  bool get canSend => status == LinkStatus.online && pendingId == null;

  ConversationState copyWith({
    LinkStatus? status,
    List<ChatEntry>? entries,
    String? Function()? pendingId,
    PendingConfirmation? Function()? confirmation,
  }) {
    return ConversationState(
      status: status ?? this.status,
      entries: entries ?? this.entries,
      pendingId: pendingId != null ? pendingId() : this.pendingId,
      confirmation: confirmation != null ? confirmation() : this.confirmation,
    );
  }
}

String describeError(String code) {
  return switch (code) {
    ErrorCodes.busy => 'Jarvis todavía está respondiendo.',
    ErrorCodes.refused => 'Jarvis no puede responder a eso.',
    ErrorCodes.messageTooLong => 'El mensaje es demasiado largo.',
    ErrorCodes.modelUnavailable => 'No pude obtener respuesta del modelo.',
    _ => 'Algo salió mal.',
  };
}

class ConversationController extends Notifier<ConversationState> {
  BrainLink? _link;
  var _counter = 0;
  var _sessions = 0;

  @override
  ConversationState build() {
    final credentials = ref.watch(credentialsProvider).value;
    if (credentials == null) {
      return const ConversationState(status: LinkStatus.offline);
    }
    final link = ref.read(brainLinkFactoryProvider)(credentials);
    final subscription = link.events.listen(_onEvent);
    ref.onDispose(() {
      unawaited(subscription.cancel());
      unawaited(link.close());
    });
    _link = link;
    link.start();
    return const ConversationState();
  }

  void send(String text) {
    final content = text.trim();
    final pending = state.confirmation;
    if (pending != null && content.isNotEmpty) {
      _counter++;
      state = state.copyWith(
        entries: [
          ...state.entries,
          ChatEntry(id: 'm$_counter', speaker: Speaker.user, text: content),
        ],
      );
      switch (parseAnswer(content)) {
        case true:
          unawaited(approve(ApprovalMethod.voice));
        case null when pending.attempt == 0:
          state = state.copyWith(confirmation: pending.retry);
        case _:
          reject();
      }
      return;
    }
    final link = _link;
    if (content.isEmpty || link == null || !state.canSend) {
      return;
    }
    _counter++;
    final id = 'm$_counter';
    state = state.copyWith(
      entries: [
        ...state.entries,
        ChatEntry(id: id, speaker: Speaker.user, text: content),
      ],
      pendingId: () => id,
    );
    link.send(
      UserMessage(
        id: id,
        text: content,
        voice: ref.read(speakerVerificationProvider.notifier).take(),
      ),
    );
  }

  Future<void> approve(ApprovalMethod method) async {
    final pending = state.confirmation;
    if (pending == null) {
      return;
    }
    var used = method;
    if (pending.needsBiometric || ref.read(assistLockProvider)) {
      final verified = await ref
          .read(authenticatorProvider)
          .authenticate('Confirma con tu huella: ${pending.text}');
      if (state.confirmation?.confirmId != pending.confirmId) {
        return;
      }
      if (!verified) {
        _resolve(pending, approved: false);
        return;
      }
      used = ApprovalMethod.biometric;
    }
    _resolve(pending, approved: true, method: used);
  }

  void reject() {
    final pending = state.confirmation;
    if (pending != null) {
      _resolve(pending, approved: false);
    }
  }

  void _resolve(
    PendingConfirmation pending, {
    required bool approved,
    ApprovalMethod? method,
  }) {
    state = state.copyWith(confirmation: () => null);
    _link?.send(
      ConfirmResponse(
        confirmId: pending.confirmId,
        approved: approved,
        method: method,
      ),
    );
    if (!approved) {
      _notice('Acción cancelada.');
    }
  }

  Future<void> _askConfirmation(ConfirmRequest request) async {
    final text = await ref.read(confirmationDescriberProvider)(request);
    if (state.pendingId != request.replyTo) {
      _link?.send(
        ConfirmResponse(confirmId: request.confirmId, approved: false),
      );
      return;
    }
    state = state.copyWith(
      confirmation: () => PendingConfirmation(
        confirmId: request.confirmId,
        replyTo: request.replyTo,
        level: request.level,
        text: text,
      ),
    );
  }

  void cancel() {
    final pending = state.pendingId;
    if (pending != null) {
      _link?.send(CancelReply(replyTo: pending));
    }
  }

  void _onEvent(LinkEvent event) {
    switch (event) {
      case LinkConnecting():
        state = state.copyWith(status: LinkStatus.connecting);
      case LinkReady():
        _sessions++;
        state = state.copyWith(status: LinkStatus.online);
        if (_sessions > 1 && state.entries.isNotEmpty) {
          _notice(
            'Conexión restablecida. Jarvis empezó una conversación nueva.',
          );
        }
      case LinkDown():
        final hadPending = state.pendingId != null;
        state = state.copyWith(
          status: LinkStatus.offline,
          entries: _finishStreaming(state.entries),
          pendingId: () => null,
          confirmation: () => null,
        );
        if (hadPending) {
          _notice('Se perdió la conexión a mitad de la respuesta.');
        }
      case LinkUnauthorized():
        unawaited(ref.read(credentialsProvider.notifier).forget());
      case LinkMessage(:final message):
        _onMessage(message);
    }
  }

  void _onMessage(ServerMessage message) {
    switch (message) {
      case ToolRequest():
        unawaited(_runTool(message));
      case ConfirmRequest():
        unawaited(_askConfirmation(message));
      case SessionReady():
        break;
      case AssistantDelta(:final replyTo, :final text):
        final id = 'r-$replyTo';
        final entries = [...state.entries];
        final index = entries.indexWhere((entry) => entry.id == id);
        if (index == -1) {
          entries.add(
            ChatEntry(
              id: id,
              speaker: Speaker.jarvis,
              text: text,
              streaming: true,
            ),
          );
        } else {
          entries[index] = entries[index].copyWith(
            text: entries[index].text + text,
          );
        }
        state = state.copyWith(entries: entries);
      case AssistantDone(:final replyTo, :final text):
        final id = 'r-$replyTo';
        final entries = [...state.entries];
        final index = entries.indexWhere((entry) => entry.id == id);
        final done = ChatEntry(id: id, speaker: Speaker.jarvis, text: text);
        if (index == -1) {
          entries.add(done);
        } else {
          entries[index] = done;
        }
        state = state.copyWith(
          entries: entries,
          pendingId: () => null,
          confirmation: () => null,
        );
      case ServerError(:final code):
        state = state.copyWith(
          entries: _finishStreaming(state.entries),
          pendingId: () => null,
          confirmation: () => null,
        );
        if (code != ErrorCodes.cancelled) {
          _notice(describeError(code));
        }
    }
  }

  Future<void> _runTool(ToolRequest request) async {
    final tool = ref.read(deviceToolsProvider)[request.name];
    ToolResult result;
    if (tool == null) {
      result = ToolResult(
        callId: request.callId,
        error: 'Esa herramienta no está disponible en el teléfono.',
      );
    } else {
      try {
        result = ToolResult(
          callId: request.callId,
          output: await tool(request.input),
        );
      } on Exception {
        result = ToolResult(
          callId: request.callId,
          error: 'La herramienta falló en el teléfono.',
        );
      }
    }
    _link?.send(result);
  }

  List<ChatEntry> _finishStreaming(List<ChatEntry> entries) {
    return [
      for (final entry in entries)
        entry.streaming ? entry.copyWith(streaming: false) : entry,
    ];
  }

  void _notice(String text) {
    _counter++;
    state = state.copyWith(
      entries: [
        ...state.entries,
        ChatEntry(id: 'n$_counter', speaker: Speaker.notice, text: text),
      ],
    );
  }
}

final conversationProvider =
    NotifierProvider<ConversationController, ConversationState>(
      ConversationController.new,
    );

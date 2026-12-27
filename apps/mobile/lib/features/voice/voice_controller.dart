import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../conversation/conversation_controller.dart';
import 'sentence_buffer.dart';
import 'speech_input.dart';
import 'speech_output.dart';

enum VoicePhase { idle, listening, thinking, speaking }

class VoiceState {
  const VoiceState({
    this.phase = VoicePhase.idle,
    this.transcript = '',
    this.speakReplies = true,
    this.error,
  });

  final VoicePhase phase;
  final String transcript;
  final bool speakReplies;
  final String? error;

  VoiceState copyWith({
    VoicePhase? phase,
    String? transcript,
    bool? speakReplies,
    String? Function()? error,
  }) {
    return VoiceState(
      phase: phase ?? this.phase,
      transcript: transcript ?? this.transcript,
      speakReplies: speakReplies ?? this.speakReplies,
      error: error != null ? error() : this.error,
    );
  }
}

class VoiceController extends Notifier<VoiceState> {
  late SpeechInput _input;
  late SpeechOutput _output;
  final _sentences = SentenceBuffer();
  final _queue = <String>[];
  String? _replyId;
  String? _mutedReplyId;
  var _spokenLength = 0;
  var _speaking = false;
  var _generation = 0;

  @override
  VoiceState build() {
    _input = ref.read(speechInputProvider);
    _output = ref.read(speechOutputProvider);
    final latest = _latestReply(ref.read(conversationProvider));
    _replyId = latest?.id;
    _spokenLength = latest?.text.length ?? 0;
    ref.listen(conversationProvider, (_, next) => _onConversation(next));
    ref.onDispose(() {
      unawaited(_input.cancel());
      unawaited(_output.stop());
    });
    return const VoiceState();
  }

  Future<void> toggleListening() async {
    if (state.phase == VoicePhase.listening) {
      await _input.stop();
      return;
    }
    _interrupt();
    if (!await _input.initialize()) {
      state = state.copyWith(
        phase: VoicePhase.idle,
        error: () => 'No tengo acceso al micrófono.',
      );
      return;
    }
    state = state.copyWith(
      phase: VoicePhase.listening,
      transcript: '',
      error: () => null,
    );
    await _input.listen(
      onResult: (text, isFinal) {
        state = state.copyWith(transcript: text);
        if (isFinal) {
          _submit(text);
        }
      },
      onDone: () {
        if (state.phase == VoicePhase.listening) {
          state = state.copyWith(phase: VoicePhase.idle);
        }
      },
    );
  }

  void toggleSpeakReplies() {
    final speak = !state.speakReplies;
    if (!speak) {
      _interrupt(cancelReply: false);
    }
    state = state.copyWith(speakReplies: speak);
  }

  void stopSpeaking() => _interrupt(cancelReply: false);

  void _submit(String text) {
    final content = text.trim();
    final conversation = ref.read(conversationProvider);
    if (content.isEmpty) {
      state = state.copyWith(phase: VoicePhase.idle, transcript: '');
      return;
    }
    if (!conversation.canSend) {
      state = state.copyWith(
        phase: VoicePhase.idle,
        error: () => 'Jarvis no está disponible ahora.',
      );
      return;
    }
    state = state.copyWith(phase: VoicePhase.thinking, transcript: '');
    ref.read(conversationProvider.notifier).send(content);
  }

  void _interrupt({bool cancelReply = true}) {
    _generation++;
    _queue.clear();
    _sentences.reset();
    _mutedReplyId = _replyId;
    unawaited(_output.stop());
    if (state.phase == VoicePhase.speaking) {
      state = state.copyWith(phase: VoicePhase.idle);
    }
    if (cancelReply && ref.read(conversationProvider).pendingId != null) {
      ref.read(conversationProvider.notifier).cancel();
    }
  }

  void _onConversation(ConversationState conversation) {
    final reply = _latestReply(conversation);
    if (reply != null && reply.id != _mutedReplyId) {
      if (reply.id != _replyId) {
        _replyId = reply.id;
        _spokenLength = 0;
        _sentences.reset();
      }
      if (reply.text.length > _spokenLength) {
        final chunk = reply.text.substring(_spokenLength);
        _spokenLength = reply.text.length;
        _enqueue(_sentences.add(chunk));
      }
      if (!reply.streaming) {
        _enqueue(_sentences.flush());
      }
    }
    final waiting = state.phase == VoicePhase.thinking;
    if (waiting && conversation.pendingId == null && !_speaking) {
      state = state.copyWith(phase: VoicePhase.idle);
    }
  }

  void _enqueue(List<String> sentences) {
    if (!state.speakReplies || sentences.isEmpty) {
      return;
    }
    _queue.addAll(sentences);
    if (!_speaking) {
      unawaited(_drain());
    }
  }

  Future<void> _drain() async {
    _speaking = true;
    final generation = _generation;
    state = state.copyWith(phase: VoicePhase.speaking);
    while (_queue.isNotEmpty && generation == _generation) {
      await _output.speak(_queue.removeAt(0));
    }
    _speaking = false;
    if (generation == _generation && state.phase == VoicePhase.speaking) {
      final pending = ref.read(conversationProvider).pendingId != null;
      state = state.copyWith(
        phase: pending ? VoicePhase.thinking : VoicePhase.idle,
      );
    }
  }

  ChatEntry? _latestReply(ConversationState conversation) {
    for (final entry in conversation.entries.reversed) {
      if (entry.speaker == Speaker.jarvis) {
        return entry;
      }
      if (entry.speaker == Speaker.user) {
        return null;
      }
    }
    return null;
  }
}

final voiceProvider = NotifierProvider<VoiceController, VoiceState>(
  VoiceController.new,
);

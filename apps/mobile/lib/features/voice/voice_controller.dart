import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../assist/assist_session.dart';
import '../conversation/conversation_controller.dart';
import 'dictation_settings.dart';
import 'sentence_buffer.dart';
import 'speech_input.dart';
import 'speech_output.dart';
import '../confirmation/confirmation.dart';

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
  late DictationSettings _settings;
  final _sentences = SentenceBuffer();
  final _queue = <String>[];
  final _committed = <String>[];
  var _segment = '';
  var _dictation = 0;
  Timer? _silence;
  String? _replyId;
  String? _mutedReplyId;
  var _spokenLength = 0;
  var _speaking = false;
  var _generation = 0;
  String? _askedConfirmation;
  var _listenAfterSpeaking = false;
  var _failures = 0;
  var _holdingAudio = false;

  @override
  VoiceState build() {
    _input = ref.read(speechInputProvider);
    _output = ref.read(speechOutputProvider);
    _settings = ref.read(dictationSettingsProvider);
    final latest = _latestReply(ref.read(conversationProvider));
    _replyId = latest?.id;
    _spokenLength = latest?.text.length ?? 0;
    ref.listen(conversationProvider, (_, next) => _onConversation(next));
    ref.onDispose(() {
      _dictation++;
      _silence?.cancel();
      unawaited(_input.cancel());
      unawaited(_output.stop());
      if (_holdingAudio) {
        unawaited(_input.releaseAudio());
      }
    });
    return const VoiceState();
  }

  bool get _dictating => state.phase == VoicePhase.listening;

  String get _transcript =>
      [..._committed, _segment].where((part) => part.isNotEmpty).join(' ');

  Future<void> toggleListening() async {
    if (_dictating) {
      await _finishDictation(send: true);
      return;
    }
    _interrupt();
    if (!await _input.initialize()) {
      state = state.copyWith(
        phase: VoicePhase.idle,
        error: () =>
            'No tengo acceso al micrófono. Si Android te lo pide, acéptalo y '
            'vuelve a tocarlo.',
      );
      _releaseAudio();
      return;
    }
    if (!_holdingAudio) {
      _holdingAudio = true;
      await _input.holdAudio();
    }
    _dictation++;
    _failures = 0;
    _committed.clear();
    _segment = '';
    state = state.copyWith(
      phase: VoicePhase.listening,
      transcript: '',
      error: () => null,
    );
    _armSilence(_settings.giveUpAfter);
    await _listenSegment(_dictation);
  }

  Future<void> discardDictation() => _finishDictation(send: false);

  Future<String> takeTranscript() async {
    final text = _transcript;
    await _finishDictation(send: false);
    return text;
  }

  void toggleSpeakReplies() {
    final speak = !state.speakReplies;
    if (!speak) {
      _interrupt(cancelReply: false);
    }
    state = state.copyWith(speakReplies: speak);
  }

  void stopSpeaking() => _interrupt(cancelReply: false);

  Future<void> _listenSegment(int dictation) async {
    await _input.listen(
      onResult: (text, isFinal) {
        if (dictation != _dictation) {
          return;
        }
        _failures = 0;
        _segment = text;
        if (isFinal) {
          _commitSegment();
        }
        state = state.copyWith(transcript: _transcript);
        _armSilence(_settings.autoSendAfter);
      },
      onDone: (error) {
        if (dictation != _dictation) {
          return;
        }
        _commitSegment();
        if (error != null && ++_failures >= _settings.maxFailures) {
          unawaited(_giveUp(error));
          return;
        }
        Timer(
          error == null ? _settings.restartDelay : _settings.retryDelay,
          () {
            if (dictation == _dictation && _dictating) {
              unawaited(_listenSegment(dictation));
            }
          },
        );
      },
    );
  }

  Future<void> _giveUp(String error) async {
    final heard = _transcript.isNotEmpty;
    await _finishDictation(send: heard);
    state = state.copyWith(error: () => describeSpeechError(error));
  }

  void _commitSegment() {
    final segment = _segment.trim();
    if (segment.isNotEmpty) {
      _committed.add(segment);
    }
    _segment = '';
  }

  void _armSilence(Duration after) {
    _silence?.cancel();
    final dictation = _dictation;
    _silence = Timer(after, () {
      if (dictation == _dictation && _dictating) {
        unawaited(_finishDictation(send: true));
      }
    });
  }

  Future<void> _finishDictation({required bool send}) async {
    if (!_dictating) {
      return;
    }
    final text = _transcript;
    _dictation++;
    _silence?.cancel();
    _committed.clear();
    _segment = '';
    state = state.copyWith(phase: VoicePhase.idle, transcript: '');
    await _input.cancel();
    if (send) {
      _submit(text);
    }
    _releaseAudio();
  }

  void _releaseAudio() {
    final conversation = ref.read(conversationProvider);
    if (!_holdingAudio ||
        _dictating ||
        _speaking ||
        state.phase == VoicePhase.thinking ||
        conversation.pendingId != null ||
        conversation.confirmation != null) {
      return;
    }
    _holdingAudio = false;
    unawaited(_input.releaseAudio());
  }

  void _submit(String text) {
    final content = text.trim();
    if (content.isEmpty) {
      return;
    }
    final conversation = ref.read(conversationProvider);
    if (!conversation.canSend && conversation.confirmation == null) {
      state = state.copyWith(error: () => 'Jarvis no está disponible ahora.');
      return;
    }
    state = state.copyWith(phase: VoicePhase.thinking);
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
    _listenAfterSpeaking = false;
    final conversation = ref.read(conversationProvider);
    if (cancelReply &&
        conversation.pendingId != null &&
        conversation.confirmation == null) {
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
    final confirmation = conversation.confirmation;
    if (confirmation != null && confirmation.key != _askedConfirmation) {
      _askedConfirmation = confirmation.key;
      if (state.speakReplies) {
        _listenAfterSpeaking = true;
        _enqueue([..._sentences.flush(), _question(confirmation)]);
      }
    }
    final waiting = state.phase == VoicePhase.thinking;
    if (waiting && conversation.pendingId == null && !_speaking) {
      state = state.copyWith(phase: VoicePhase.idle);
    }
    _releaseAudio();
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
    if (generation == _generation && _listenAfterSpeaking) {
      _listenAfterSpeaking = false;
      if (ref.read(conversationProvider).confirmation != null) {
        state = state.copyWith(phase: VoicePhase.idle);
        unawaited(toggleListening());
        return;
      }
    }
    if (generation == _generation && state.phase == VoicePhase.speaking) {
      final pending = ref.read(conversationProvider).pendingId != null;
      state = state.copyWith(
        phase: pending ? VoicePhase.thinking : VoicePhase.idle,
      );
    }
    _releaseAudio();
  }

  String _question(PendingConfirmation confirmation) {
    final question = confirmation.needsBiometric || ref.read(assistLockProvider)
        ? 'Para hacerlo necesito tu huella. ¿Lo confirmas?'
        : '¿Lo confirmas?';
    if (confirmation.attempt > 0) {
      return 'No te entendí. ${confirmation.text}. ¿Lo confirmo, sí o no?';
    }
    return '${confirmation.text}. $question';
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

String describeSpeechError(String error) => switch (error) {
  'network' || 'network_timeout' =>
    'No hay conexión para reconocer la voz. Toca el micrófono para intentarlo '
        'otra vez.',
  'permission' => 'Jarvis no tiene permiso para usar el micrófono.',
  'language' =>
    'El reconocimiento de voz no tiene disponible tu idioma en este momento.',
  _ =>
    'El reconocimiento de voz dejó de responder ($error). Toca el micrófono '
        'para intentarlo otra vez.',
};

final voiceProvider = NotifierProvider<VoiceController, VoiceState>(
  VoiceController.new,
);

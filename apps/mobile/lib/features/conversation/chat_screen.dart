import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:jarvis_protocol/jarvis_protocol.dart';
import 'package:material_ui/material_ui.dart';

import '../assist/assist_session.dart';
import '../assist/wake_tools.dart';
import '../confirmation/confirmation.dart';
import '../pairing/credentials_controller.dart';
import '../tools/comms_tools.dart';
import '../tools/notification_tools.dart';
import '../tools/phone_tools.dart';
import '../tools/system_tools.dart';
import '../voice/voice_controller.dart';
import '../voice/voice_enrollment_screen.dart';
import 'conversation_controller.dart';

class ChatScreen extends ConsumerStatefulWidget {
  const ChatScreen({super.key});

  @override
  ConsumerState<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends ConsumerState<ChatScreen> {
  final _input = TextEditingController();

  @override
  void dispose() {
    _input.dispose();
    super.dispose();
  }

  Future<void> _toggleWakeWord() async {
    final messenger = ScaffoldMessenger.of(context);
    String text;
    try {
      final state = await ref.read(wakeToolsProvider).toggle();
      final word = WakeTools.describe(state)['palabra'];
      text = state.enabled
          ? 'Jarvis te escuchará cuando digas «$word».'
          : 'Jarvis dejó de esperar la palabra de activación.';
    } on Exception {
      text = 'No se pudo cambiar la palabra de activación.';
    }
    messenger.showSnackBar(SnackBar(content: Text(text)));
  }

  Future<void> _changeWakeSensitivity() async {
    final messenger = ScaffoldMessenger.of(context);
    String text;
    try {
      final state = await ref.read(wakeToolsProvider).nextSensitivity();
      text = 'Sensibilidad de la palabra de activación: ${state.sensitivity}.';
    } on Exception {
      text = 'No se pudo cambiar la sensibilidad.';
    }
    messenger.showSnackBar(SnackBar(content: Text(text)));
  }

  void _send() {
    ref.read(conversationProvider.notifier).send(_input.text);
    _input.clear();
  }

  @override
  Widget build(BuildContext context) {
    final conversation = ref.watch(conversationProvider);
    final controller = ref.read(conversationProvider.notifier);
    final voice = ref.watch(voiceProvider);
    final voiceController = ref.read(voiceProvider.notifier);
    final colors = Theme.of(context).colorScheme;
    final online = conversation.status == LinkStatus.online;
    final listening = voice.phase == VoicePhase.listening;
    ref.watch(assistSessionProvider);
    final locked = ref.watch(assistLockProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Jarvis'),
        actions: [
          IconButton(
            key: const Key('chat-voice-toggle'),
            tooltip: voice.speakReplies ? 'Silenciar a Jarvis' : 'Activar voz',
            onPressed: voiceController.toggleSpeakReplies,
            icon: Icon(voice.speakReplies ? Icons.volume_up : Icons.volume_off),
          ),
          _StatusDot(status: conversation.status),
          if (!locked)
            PopupMenuButton<void>(
              itemBuilder: (context) => [
                PopupMenuItem(
                  onTap: () => unawaited(_toggleWakeWord()),
                  child: const Text('Palabra de activación'),
                ),
                PopupMenuItem(
                  onTap: () => unawaited(_changeWakeSensitivity()),
                  child: const Text('Sensibilidad de la palabra'),
                ),
                PopupMenuItem(
                  onTap: () => unawaited(
                    Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => const VoiceEnrollmentScreen(),
                      ),
                    ),
                  ),
                  child: const Text('Registrar mi voz'),
                ),
                PopupMenuItem(
                  onTap: () =>
                      ref.read(launcherApiProvider).openAssistantSettings(),
                  child: const Text('Usar Jarvis como asistente'),
                ),
                PopupMenuItem(
                  onTap: () =>
                      ref.read(notificationsApiProvider).openAccessSettings(),
                  child: const Text('Acceso a notificaciones'),
                ),
                PopupMenuItem(
                  onTap: () => ref.read(deviceApiProvider).openPolicySettings(),
                  child: const Text('Acceso a No molestar'),
                ),
                PopupMenuItem(
                  onTap: () => ref.read(commsApiProvider).requestPermissions(),
                  child: const Text('Permisos de llamadas y contactos'),
                ),
                PopupMenuItem(
                  onTap: () =>
                      ref.read(commsApiProvider).openAccessibilitySettings(),
                  child: const Text('Envío por WhatsApp'),
                ),
                PopupMenuItem(
                  onTap: () =>
                      ref.read(deviceApiProvider).openOverlaySettings(),
                  child: const Text('Abrir apps en segundo plano'),
                ),
                PopupMenuItem(
                  onTap: () => ref.read(systemApiProvider).requestShizuku(),
                  child: const Text('Activar Shizuku'),
                ),
                PopupMenuItem(
                  onTap: () => ref.read(credentialsProvider.notifier).forget(),
                  child: const Text('Olvidar este Brain'),
                ),
              ],
            ),
        ],
      ),
      body: Column(
        children: [
          Expanded(
            child: locked
                ? const _LockedNotice()
                : ListView(
                    reverse: true,
                    padding: const EdgeInsets.all(16),
                    children: [
                      for (final entry in conversation.entries.reversed)
                        _Bubble(entry: entry),
                    ],
                  ),
          ),
          if (conversation.confirmation case final confirmation?)
            _ConfirmationCard(
              confirmation: confirmation,
              locked: locked,
              onApprove: () =>
                  unawaited(controller.approve(ApprovalMethod.button)),
              onReject: controller.reject,
            ),
          if (listening)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 8, 0),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      voice.transcript.isEmpty
                          ? 'Te escucho…'
                          : voice.transcript,
                      key: const Key('chat-transcript'),
                      style: TextStyle(color: colors.primary),
                    ),
                  ),
                  TextButton(
                    key: const Key('chat-edit'),
                    onPressed: () async {
                      final text = await voiceController.takeTranscript();
                      _input.text = text;
                    },
                    child: const Text('Editar'),
                  ),
                  TextButton(
                    key: const Key('chat-discard'),
                    onPressed: voiceController.discardDictation,
                    child: const Text('Descartar'),
                  ),
                ],
              ),
            )
          else if (voice.error != null)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Text(voice.error!, style: TextStyle(color: colors.error)),
            ),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 8, 8),
              child: Row(
                children: [
                  IconButton(
                    key: const Key('chat-mic'),
                    tooltip: listening ? 'Enviar ahora' : 'Hablar',
                    onPressed: online ? voiceController.toggleListening : null,
                    icon: Icon(
                      listening ? Icons.check_circle : Icons.mic,
                      color: colors.primary,
                    ),
                  ),
                  if (locked)
                    const Expanded(
                      child: Text(
                        'Habla con Jarvis o desbloquea el teléfono para '
                        'escribir.',
                        key: Key('chat-locked-hint'),
                      ),
                    )
                  else
                    Expanded(
                      child: TextField(
                        key: const Key('chat-input'),
                        controller: _input,
                        enabled: conversation.status == LinkStatus.online,
                        textInputAction: TextInputAction.send,
                        onSubmitted: (_) => _send(),
                        decoration: InputDecoration(
                          hintText: conversation.status == LinkStatus.online
                              ? 'Escribe a Jarvis'
                              : 'Conectando con el Brain…',
                        ),
                      ),
                    ),
                  if (conversation.pendingId != null)
                    IconButton(
                      key: const Key('chat-cancel'),
                      tooltip: 'Detener',
                      onPressed: controller.cancel,
                      icon: const Icon(Icons.stop_circle_outlined),
                    )
                  else
                    IconButton(
                      key: const Key('chat-send'),
                      tooltip: 'Enviar',
                      onPressed: conversation.canSend ? _send : null,
                      icon: Icon(Icons.send, color: colors.primary),
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ConfirmationCard extends StatelessWidget {
  const _ConfirmationCard({
    required this.confirmation,
    required this.locked,
    required this.onApprove,
    required this.onReject,
  });

  final PendingConfirmation confirmation;
  final bool locked;
  final VoidCallback onApprove;
  final VoidCallback onReject;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Card(
      key: const Key('chat-confirmation'),
      margin: const EdgeInsets.fromLTRB(16, 8, 16, 0),
      color: colors.secondaryContainer,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              confirmation.text,
              style: TextStyle(color: colors.onSecondaryContainer),
            ),
            const SizedBox(height: 12),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                TextButton(
                  key: const Key('chat-confirmation-reject'),
                  onPressed: onReject,
                  child: const Text('Cancelar'),
                ),
                const SizedBox(width: 8),
                FilledButton.icon(
                  key: const Key('chat-confirmation-approve'),
                  onPressed: onApprove,
                  icon: Icon(
                    confirmation.needsBiometric || locked
                        ? Icons.fingerprint
                        : Icons.check,
                  ),
                  label: const Text('Confirmar'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _LockedNotice extends StatelessWidget {
  const _LockedNotice();

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Center(
      key: const Key('chat-locked'),
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.lock_outline, size: 48, color: colors.primary),
            const SizedBox(height: 16),
            const Text(
              'El teléfono está bloqueado. Jarvis te escucha y te responde en '
              'voz alta; desbloquéalo para ver la conversación.',
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }
}

class _StatusDot extends StatelessWidget {
  const _StatusDot({required this.status});

  final LinkStatus status;

  @override
  Widget build(BuildContext context) {
    final (color, label) = switch (status) {
      LinkStatus.online => (Colors.greenAccent, 'Conectado'),
      LinkStatus.connecting => (Colors.amberAccent, 'Conectando'),
      LinkStatus.offline => (Colors.redAccent, 'Sin conexión'),
    };
    return Tooltip(
      message: label,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8),
        child: Icon(Icons.circle, size: 12, color: color),
      ),
    );
  }
}

class _Bubble extends StatelessWidget {
  const _Bubble({required this.entry});

  final ChatEntry entry;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    if (entry.speaker == Speaker.notice) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Text(
          entry.text,
          textAlign: TextAlign.center,
          style: TextStyle(color: colors.outline, fontSize: 13),
        ),
      );
    }
    final mine = entry.speaker == Speaker.user;
    return Align(
      alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 4),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        constraints: const BoxConstraints(maxWidth: 320),
        decoration: BoxDecoration(
          color: mine ? colors.primaryContainer : colors.surfaceContainerHigh,
          borderRadius: BorderRadius.circular(16),
        ),
        child: Text(entry.streaming ? '${entry.text}▍' : entry.text),
      ),
    );
  }
}

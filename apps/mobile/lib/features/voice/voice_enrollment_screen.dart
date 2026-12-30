import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'voice_enrollment.dart';

class VoiceEnrollmentScreen extends ConsumerWidget {
  const VoiceEnrollmentScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final enrollment = ref.watch(voiceEnrollmentProvider);
    final controller = ref.read(voiceEnrollmentProvider.notifier);
    final text = Theme.of(context).textTheme;

    return Scaffold(
      appBar: AppBar(title: const Text('Registrar mi voz')),
      body: ListView(
        padding: const EdgeInsets.all(24),
        children: [
          Text(
            'Jarvis aprende cómo suena tu voz para saber cuándo eres tú quien '
            'le habla. Pulsa Grabar y di «Jarvis» con naturalidad. Repítelo '
            'entre ${enrollment.minTakes} y ${enrollment.maxTakes} veces, '
            'cambiando un poco el tono y la distancia al teléfono.',
            style: text.bodyLarge,
          ),
          const SizedBox(height: 8),
          Text(
            'La huella se guarda cifrada en este teléfono y nunca se envía al '
            'Brain.',
            style: text.bodySmall,
          ),
          const SizedBox(height: 24),
          Text(
            'Grabaciones: ${enrollment.takes} de ${enrollment.minTakes}',
            key: const Key('enrollment-takes'),
            style: text.titleMedium,
          ),
          const SizedBox(height: 8),
          LinearProgressIndicator(
            value: (enrollment.takes / enrollment.minTakes).clamp(0, 1),
          ),
          const SizedBox(height: 24),
          FilledButton.icon(
            key: const Key('enrollment-record'),
            onPressed: enrollment.canRecord
                ? () => unawaited(controller.recordTake())
                : null,
            icon: Icon(enrollment.busy ? Icons.mic : Icons.mic_none),
            label: Text(enrollment.busy ? 'Di «Jarvis» ahora' : 'Grabar'),
          ),
          if (enrollment.message case final message?) ...[
            const SizedBox(height: 16),
            Text(message, key: const Key('enrollment-message')),
          ],
          if (enrollment.similarity case final similarity?)
            Text(
              'Parecido con las anteriores: ${_percent(similarity)}',
              style: text.bodySmall,
            ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  key: const Key('enrollment-cancel'),
                  onPressed: !enrollment.busy && enrollment.takes > 0
                      ? () => unawaited(controller.cancel())
                      : null,
                  child: const Text('Empezar de nuevo'),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: FilledButton.tonal(
                  key: const Key('enrollment-finish'),
                  onPressed: enrollment.canFinish
                      ? () => unawaited(controller.finish())
                      : null,
                  child: const Text('Terminar'),
                ),
              ),
            ],
          ),
          if (enrollment.consistency case final consistency?) ...[
            const SizedBox(height: 16),
            Text(
              'Coherencia de las grabaciones: ${_percent(consistency)}',
              key: const Key('enrollment-consistency'),
            ),
          ],
          if (enrollment.enrolled) ...[
            const Divider(height: 48),
            Text('Tu voz está registrada', style: text.titleMedium),
            const SizedBox(height: 8),
            const Text(
              'Prueba a decir «Jarvis» para ver si te reconoce. También puedes '
              'pedirle a otra persona que lo pruebe: su resultado debería '
              'quedar claramente por debajo del tuyo.',
            ),
            const SizedBox(height: 16),
            OutlinedButton.icon(
              key: const Key('enrollment-test'),
              onPressed: enrollment.busy
                  ? null
                  : () => unawaited(controller.testVoice()),
              icon: const Icon(Icons.record_voice_over),
              label: const Text('Probar mi voz'),
            ),
            if (enrollment.testScore case final score?) ...[
              const SizedBox(height: 8),
              Text(
                '${_matchText(matchFor(score))} (${_percent(score)})',
                key: const Key('enrollment-test-result'),
              ),
            ],
            const SizedBox(height: 16),
            TextButton.icon(
              key: const Key('enrollment-delete'),
              onPressed: enrollment.busy
                  ? null
                  : () => unawaited(_confirmDelete(context, controller)),
              icon: const Icon(Icons.delete_outline),
              label: const Text('Borrar mi voz'),
            ),
          ],
          if (kDebugMode) ...[
            const Divider(height: 48),
            OutlinedButton(
              key: const Key('enrollment-model-check'),
              onPressed: enrollment.busy
                  ? null
                  : () => unawaited(controller.checkModel()),
              child: const Text('Comprobar el modelo'),
            ),
            if (enrollment.modelScore case final score?)
              Text(
                'Parecido con la huella de referencia: ${score.toStringAsFixed(4)}',
                key: const Key('enrollment-model-score'),
              ),
          ],
        ],
      ),
    );
  }

  static String _percent(double value) => '${(value * 100).round()} %';

  static String _matchText(VoiceMatch match) => switch (match) {
    VoiceMatch.recognized => 'Te reconozco',
    VoiceMatch.doubtful => 'No estoy seguro de que seas tú',
    VoiceMatch.unknown => 'No te reconozco',
  };

  static Future<void> _confirmDelete(
    BuildContext context,
    VoiceEnrollmentController controller,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('¿Borrar tu voz?'),
        content: const Text(
          'Jarvis dejará de reconocerte hasta que vuelvas a registrarla.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Borrar'),
          ),
        ],
      ),
    );
    if (confirmed ?? false) {
      await controller.delete();
    }
  }
}

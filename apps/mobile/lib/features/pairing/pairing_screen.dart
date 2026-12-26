import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'credentials_controller.dart';
import 'pairing_api.dart';

class PairingScreen extends ConsumerStatefulWidget {
  const PairingScreen({super.key});

  @override
  ConsumerState<PairingScreen> createState() => _PairingScreenState();
}

class _PairingScreenState extends ConsumerState<PairingScreen> {
  final _url = TextEditingController();
  final _code = TextEditingController();
  final _name = TextEditingController(text: 'Mi teléfono');
  var _busy = false;
  String? _error;

  @override
  void dispose() {
    _url.dispose();
    _code.dispose();
    _name.dispose();
    super.dispose();
  }

  Future<void> _pair() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref
          .read(credentialsProvider.notifier)
          .pair(brainUrl: _url.text, code: _code.text, deviceName: _name.text);
    } on PairingException catch (error) {
      if (mounted) {
        setState(() => _error = error.message);
      }
    } finally {
      if (mounted) {
        setState(() => _busy = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Emparejar con el Brain')),
      body: ListView(
        padding: const EdgeInsets.all(24),
        children: [
          const Text(
            'Genera un código en tu equipo con "dart run bin/admin.dart pair" '
            'y escríbelo aquí junto con la dirección del Brain.',
          ),
          const SizedBox(height: 24),
          TextField(
            key: const Key('pairing-url'),
            controller: _url,
            keyboardType: TextInputType.url,
            autocorrect: false,
            decoration: const InputDecoration(
              labelText: 'Dirección del Brain',
              hintText: 'https://tu-pc.tu-red.ts.net',
            ),
          ),
          const SizedBox(height: 16),
          TextField(
            key: const Key('pairing-code'),
            controller: _code,
            autocorrect: false,
            textCapitalization: TextCapitalization.characters,
            decoration: const InputDecoration(
              labelText: 'Código de emparejamiento',
              hintText: 'ABCD-EFGH',
            ),
          ),
          const SizedBox(height: 16),
          TextField(
            key: const Key('pairing-name'),
            controller: _name,
            decoration: const InputDecoration(
              labelText: 'Nombre de este dispositivo',
            ),
          ),
          const SizedBox(height: 24),
          if (_error != null) ...[
            Text(
              _error!,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
            const SizedBox(height: 16),
          ],
          FilledButton(
            onPressed: _busy ? null : _pair,
            child: _busy
                ? const SizedBox.square(
                    dimension: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Text('Emparejar'),
          ),
        ],
      ),
    );
  }
}

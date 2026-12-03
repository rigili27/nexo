import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/api.dart';
import '../core/pc.dart';
import '../theme.dart';

const _deviceName = 'Teléfono Android';

/// Pide un PIN a la PC, el usuario lo escribe y se guarda la PC emparejada.
/// Devuelve la PC o null si se canceló.
Future<SavedPc?> pairWithPc(BuildContext context, String host, int port) async {
  try {
    await NexoApi.requestPin(host, port, _deviceName);
  } on NexoError catch (e) {
    if (context.mounted) showMessage(context, e.message, error: true);
    return null;
  }
  if (!context.mounted) return null;
  return showDialog<SavedPc>(
    context: context,
    barrierDismissible: false,
    builder: (_) => _PairDialog(host: host, port: port),
  );
}

class _PairDialog extends StatefulWidget {
  const _PairDialog({required this.host, required this.port});
  final String host;
  final int port;

  @override
  State<_PairDialog> createState() => _PairDialogState();
}

class _PairDialogState extends State<_PairDialog> {
  final _pin = TextEditingController();
  bool _busy = false;
  String? _error;

  Future<void> _submit() async {
    if (_pin.text.length != 6 || _busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final pc = await NexoApi.pair(widget.host, widget.port, _pin.text, _deviceName);
      await PcStore.upsert(pc);
      if (mounted) Navigator.pop(context, pc);
    } on NexoError catch (e) {
      setState(() {
        _busy = false;
        _error = e.message;
      });
    }
  }

  Future<void> _newPin() async {
    try {
      await NexoApi.requestPin(widget.host, widget.port, _deviceName);
      if (mounted) setState(() => _error = 'Te mandé un PIN nuevo');
    } on NexoError catch (e) {
      if (mounted) setState(() => _error = e.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: NexoColors.surface,
      title: const Text('Emparejar con la PC'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Mirá la pantalla de tu PC: apareció un PIN de 6 números.',
              style: TextStyle(color: NexoColors.textDim)),
          const SizedBox(height: 16),
          TextField(
            controller: _pin,
            autofocus: true,
            keyboardType: TextInputType.number,
            maxLength: 6,
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 32, letterSpacing: 10, fontWeight: FontWeight.bold),
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            decoration: const InputDecoration(counterText: '', hintText: '······'),
            onChanged: (v) {
              if (v.length == 6) _submit();
            },
          ),
          if (_error != null) ...[
            const SizedBox(height: 10),
            Text(_error!, style: const TextStyle(color: NexoColors.warning)),
          ],
        ],
      ),
      actions: [
        TextButton(onPressed: _busy ? null : _newPin, child: const Text('Otro PIN')),
        TextButton(
            onPressed: _busy ? null : () => Navigator.pop(context), child: const Text('Cancelar')),
        FilledButton(
          onPressed: _busy ? null : _submit,
          child: _busy
              ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
              : const Text('Emparejar'),
        ),
      ],
    );
  }
}

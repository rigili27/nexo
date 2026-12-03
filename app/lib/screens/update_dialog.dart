import 'dart:async';

import 'package:flutter/material.dart';
import 'package:ota_update/ota_update.dart';

import '../core/updater.dart';
import '../theme.dart';

/// Busca una versión nueva y, si hay, ofrece instalarla.
/// Con [silent] no muestra nada cuando no hay novedades o falla la consulta.
Future<void> checkForUpdates(BuildContext context, {bool silent = true}) async {
  UpdateInfo? info;
  try {
    info = await Updater.check();
  } catch (e) {
    if (!silent && context.mounted) showMessage(context, 'No pude buscar actualizaciones: $e', error: true);
    return;
  }
  if (!context.mounted) return;
  if (info == null) {
    if (silent) return;
    final current = await Updater.currentVersion();
    if (context.mounted) showMessage(context, 'Ya tenés la última versión ($current)');
    return;
  }
  final update = info;
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      backgroundColor: NexoColors.surface,
      icon: const Icon(Icons.system_update, color: NexoColors.accent, size: 36),
      title: Text('Nexo ${update.version} disponible'),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxHeight: 260),
        child: SingleChildScrollView(
          child: Text(update.notes.isEmpty ? 'Hay una versión nueva de la app.' : update.notes,
              style: const TextStyle(color: NexoColors.textDim)),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Más tarde')),
        FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Actualizar')),
      ],
    ),
  );
  if (ok == true && context.mounted) {
    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _ProgressDialog(info: update),
    );
  }
}

class _ProgressDialog extends StatefulWidget {
  const _ProgressDialog({required this.info});
  final UpdateInfo info;

  @override
  State<_ProgressDialog> createState() => _ProgressDialogState();
}

class _ProgressDialogState extends State<_ProgressDialog> {
  StreamSubscription<OtaEvent>? _sub;
  double? _progress;
  String _text = 'Descargando…';
  bool _done = false;

  @override
  void initState() {
    super.initState();
    try {
      _sub = Updater.install(widget.info).listen(_onEvent, onError: (e) => _fail('$e'));
    } catch (e) {
      _fail('$e');
    }
  }

  void _onEvent(OtaEvent e) {
    if (!mounted) return;
    setState(() {
      switch (e.status) {
        case OtaStatus.DOWNLOADING:
          _progress = (double.tryParse(e.value ?? '') ?? 0) / 100;
          _text = 'Descargando… ${e.value ?? 0}%';
        case OtaStatus.INSTALLING:
        case OtaStatus.INSTALLATION_DONE:
          _progress = 1;
          _text = 'Abriendo el instalador de Android…';
          _done = true;
        case OtaStatus.PERMISSION_NOT_GRANTED_ERROR:
          _fail('Android pide permiso: activá "Instalar apps desconocidas" para Nexo y probá de nuevo.');
        case OtaStatus.CHECKSUM_ERROR:
          _fail('El archivo bajado está dañado (no coincide el SHA-256).');
        case OtaStatus.CANCELED:
          _fail('Actualización cancelada.');
        default:
          _fail('No se pudo actualizar: ${e.value ?? e.status.name}');
      }
    });
  }

  void _fail(String msg) {
    _text = msg;
    _done = true;
    _progress = null;
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: NexoColors.surface,
      title: Text('Actualizando a ${widget.info.version}'),
      content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(_text),
        const SizedBox(height: 16),
        if (!_done || _progress != null) LinearProgressIndicator(value: _progress),
      ]),
      actions: [
        if (_done) TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cerrar')),
      ],
    );
  }
}

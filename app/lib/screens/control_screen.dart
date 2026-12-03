import 'package:flutter/material.dart';

import '../core/connection.dart';
import '../core/pc.dart';
import '../theme.dart';
import 'launcher_tab.dart';
import 'media_tab.dart';
import 'pair_dialog.dart';
import 'power_tab.dart';
import 'touchpad_tab.dart';

class ControlScreen extends StatefulWidget {
  const ControlScreen({super.key, required this.pc});
  final SavedPc pc;

  @override
  State<ControlScreen> createState() => _ControlScreenState();
}

class _ControlScreenState extends State<ControlScreen> with WidgetsBindingObserver {
  late PcConnection _conn;
  int _tab = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _conn = PcConnection(widget.pc)..connect();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // al volver a la app, reconectar enseguida en vez de esperar el reintento
    if (state == AppLifecycleState.resumed && _conn.status != ConnStatus.connected) {
      _conn.reconnectNow();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _conn.dispose();
    super.dispose();
  }

  Future<void> _repair() async {
    final pc = await pairWithPc(context, widget.pc.host, widget.pc.port);
    if (pc == null || !mounted) return;
    setState(() {
      _conn.dispose();
      _conn = PcConnection(pc)..connect();
    });
  }

  @override
  Widget build(BuildContext context) {
    final tabs = [
      MediaTab(conn: _conn),
      LauncherTab(conn: _conn),
      TouchpadTab(conn: _conn),
      PowerTab(conn: _conn),
    ];
    return ListenableBuilder(
      listenable: _conn,
      builder: (context, _) => Scaffold(
        appBar: AppBar(
          titleSpacing: 0,
          title: Row(children: [
            Icon(osIcon(widget.pc.os), size: 22, color: NexoColors.accent),
            const SizedBox(width: 10),
            Flexible(child: Text(widget.pc.name, overflow: TextOverflow.ellipsis)),
          ]),
          actions: [_StatusChip(status: _conn.status, onRetry: _conn.reconnectNow), const SizedBox(width: 12)],
        ),
        body: Column(children: [
          if (_conn.status == ConnStatus.unauthorized)
            MaterialBanner(
              backgroundColor: NexoColors.surfaceHigh,
              content: const Text('La PC ya no reconoce este teléfono (¿la desvinculaste?).'),
              actions: [FilledButton(onPressed: _repair, child: const Text('Emparejar de nuevo'))],
            ),
          Expanded(child: IndexedStack(index: _tab, children: tabs)),
        ]),
        bottomNavigationBar: NavigationBar(
          selectedIndex: _tab,
          onDestinationSelected: (i) => setState(() => _tab = i),
          destinations: const [
            NavigationDestination(icon: Icon(Icons.graphic_eq), label: 'Media'),
            NavigationDestination(icon: Icon(Icons.apps_rounded), label: 'Apps'),
            NavigationDestination(icon: Icon(Icons.mouse_outlined), label: 'Touchpad'),
            NavigationDestination(icon: Icon(Icons.power_settings_new), label: 'Sistema'),
          ],
        ),
      ),
    );
  }
}

class _StatusChip extends StatelessWidget {
  const _StatusChip({required this.status, required this.onRetry});
  final ConnStatus status;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final (label, color) = switch (status) {
      ConnStatus.connected => ('Conectado', NexoColors.accent),
      ConnStatus.connecting => ('Conectando…', NexoColors.warning),
      ConnStatus.disconnected => ('Sin conexión', NexoColors.danger),
      ConnStatus.unauthorized => ('Sin permiso', NexoColors.danger),
    };
    return ActionChip(
      onPressed: status == ConnStatus.disconnected ? onRetry : null,
      avatar: Icon(Icons.circle, size: 10, color: color),
      label: Text(label, style: const TextStyle(fontSize: 12)),
      backgroundColor: NexoColors.surface,
      side: BorderSide.none,
    );
  }
}

/// Muestra un mensaje si la acción falla (sin conexión, error de la PC…).
Future<void> runAction(BuildContext context, Future<dynamic> Function() action, {String? ok}) async {
  try {
    await action();
    if (ok != null && context.mounted) showMessage(context, ok);
  } catch (e) {
    if (context.mounted) showMessage(context, e.toString(), error: true);
  }
}

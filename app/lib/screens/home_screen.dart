import 'package:flutter/material.dart';

import '../core/api.dart';
import '../core/discovery.dart';
import '../core/pc.dart';
import '../core/updater.dart';
import '../theme.dart';
import 'control_screen.dart';
import 'pair_dialog.dart';
import 'update_dialog.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final _discovery = PcDiscovery();
  List<SavedPc> _saved = [];
  String _version = '';

  @override
  void initState() {
    super.initState();
    _discovery.addListener(_onDiscovery);
    _discovery.start();
    _load();
    Updater.currentVersion().then((v) => mounted ? setState(() => _version = v) : null);
    // busca actualizaciones al abrir la app (sin molestar si no hay)
    WidgetsBinding.instance.addPostFrameCallback((_) => checkForUpdates(context));
  }

  Future<void> _load() async {
    final pcs = await PcStore.load();
    if (mounted) setState(() => _saved = pcs);
  }

  /// Si una PC guardada aparece con otra IP (DHCP), se actualiza sola.
  void _onDiscovery() {
    for (final pc in _saved) {
      final found = _discovery.byId(pc.id);
      if (found != null && (found.host != pc.host || found.port != pc.port)) {
        pc.host = found.host;
        pc.port = found.port;
        PcStore.upsert(pc);
      }
    }
    setState(() {});
  }

  @override
  void dispose() {
    _discovery.removeListener(_onDiscovery);
    _discovery.dispose();
    super.dispose();
  }

  Future<void> _open(SavedPc pc) async {
    await Navigator.push(context, MaterialPageRoute(builder: (_) => ControlScreen(pc: pc)));
    _load();
  }

  Future<void> _pair(String host, int port) async {
    final pc = await pairWithPc(context, host, port);
    await _load();
    if (pc != null && mounted) _open(pc);
  }

  Future<void> _addManual() async {
    final hostCtrl = TextEditingController();
    final portCtrl = TextEditingController(text: '8765');
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: NexoColors.surface,
        title: const Text('Agregar por IP'),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(
            controller: hostCtrl,
            autofocus: true,
            keyboardType: TextInputType.url,
            decoration: const InputDecoration(labelText: 'IP de la PC', hintText: '192.168.0.10'),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: portCtrl,
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(labelText: 'Puerto'),
          ),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancelar')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Conectar')),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    final host = hostCtrl.text.trim();
    final port = int.tryParse(portCtrl.text.trim()) ?? 8765;
    try {
      await NexoApi.health(host, port);
      if (mounted) await _pair(host, port);
    } on NexoError catch (e) {
      if (mounted) showMessage(context, e.message, error: true);
    }
  }

  Future<void> _remove(SavedPc pc) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: NexoColors.surface,
        title: Text('¿Olvidar "${pc.name}"?'),
        content: const Text('Vas a tener que emparejarla de nuevo con un PIN.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancelar')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Olvidar')),
        ],
      ),
    );
    if (ok == true) {
      await PcStore.remove(pc.id);
      _load();
    }
  }

  @override
  Widget build(BuildContext context) {
    final savedIds = _saved.map((p) => p.id).toSet();
    final newOnes = _discovery.found.where((f) => !savedIds.contains(f.id)).toList();

    return Scaffold(
      appBar: AppBar(
        title: const Text('Nexo'),
        actions: [
          PopupMenuButton<String>(
            color: NexoColors.surfaceHigh,
            onSelected: (_) => checkForUpdates(context, silent: false),
            itemBuilder: (_) => [
              PopupMenuItem(
                value: 'update',
                child: ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.system_update),
                  title: const Text('Buscar actualizaciones'),
                  subtitle: Text('Versión instalada: $_version'),
                ),
              ),
            ],
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _addManual,
        icon: const Icon(Icons.add),
        label: const Text('Agregar por IP'),
      ),
      body: RefreshIndicator(
        onRefresh: () async {
          await _discovery.stop();
          await _discovery.start();
          await _load();
        },
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 100),
          children: [
            const _Greeting(),
            const SizedBox(height: 24),
            if (_saved.isNotEmpty) ...[
              const _SectionTitle('Mis PCs'),
              for (final pc in _saved)
                _PcTile(
                  name: pc.name,
                  os: pc.os,
                  subtitle: '${pc.host}:${pc.port}',
                  online: _discovery.byId(pc.id) != null,
                  onTap: () => _open(pc),
                  onLongPress: () => _remove(pc),
                ),
              const SizedBox(height: 16),
            ],
            const _SectionTitle('Encontradas en tu WiFi'),
            if (newOnes.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: Row(children: [
                  const SizedBox(
                      width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      _discovery.error ??
                          'Buscando PCs con el agente Nexo… (si no aparece, agregala por IP)',
                      style: const TextStyle(color: NexoColors.textDim),
                    ),
                  ),
                ]),
              ),
            for (final f in newOnes)
              _PcTile(
                name: f.name,
                os: f.os,
                subtitle: 'Tocá para emparejar · ${f.host}',
                online: true,
                isNew: true,
                onTap: () => _pair(f.host, f.port),
              ),
          ],
        ),
      ),
    );
  }
}

class _Greeting extends StatelessWidget {
  const _Greeting();

  @override
  Widget build(BuildContext context) {
    final hour = DateTime.now().hour;
    final hello = hour < 12 ? 'Buen día' : (hour < 20 ? 'Buenas tardes' : 'Buenas noches');
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        gradient: const LinearGradient(
          colors: [NexoColors.primary, Color(0xFF4B39C8)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
      ),
      child: Row(children: [
        Container(
          width: 56,
          height: 56,
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.18),
            shape: BoxShape.circle,
          ),
          child: const Icon(Icons.smart_toy_outlined, size: 32, color: Colors.white),
        ),
        const SizedBox(width: 16),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('$hello 👋',
                style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700)),
            const SizedBox(height: 4),
            Text('¿Qué PC controlamos?',
                style: TextStyle(color: Colors.white.withValues(alpha: 0.8))),
          ]),
        ),
      ]),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 8, left: 4),
        child: Text(text.toUpperCase(),
            style: const TextStyle(
                color: NexoColors.textDim, fontSize: 12, letterSpacing: 1.2, fontWeight: FontWeight.w600)),
      );
}

class _PcTile extends StatelessWidget {
  const _PcTile({
    required this.name,
    required this.os,
    required this.subtitle,
    required this.online,
    required this.onTap,
    this.onLongPress,
    this.isNew = false,
  });

  final String name, os, subtitle;
  final bool online, isNew;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Card(
        clipBehavior: Clip.antiAlias,
        child: ListTile(
          contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          onTap: onTap,
          onLongPress: onLongPress,
          leading: CircleAvatar(
            radius: 24,
            backgroundColor: NexoColors.surfaceHigh,
            child: Icon(osIcon(os), color: os == 'windows' ? const Color(0xFF4FC3F7) : NexoColors.accent),
          ),
          title: Text(name, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 17)),
          subtitle: Text(subtitle, style: const TextStyle(color: NexoColors.textDim)),
          trailing: isNew
              ? const Icon(Icons.link, color: NexoColors.primary)
              : Icon(Icons.circle, size: 12, color: online ? NexoColors.accent : NexoColors.textDim),
        ),
      ),
    );
  }
}

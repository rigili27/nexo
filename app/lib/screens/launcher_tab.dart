import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/connection.dart';
import '../theme.dart';
import 'control_screen.dart';

const _icons = <String, IconData>{
  'browser': Icons.public,
  'music': Icons.music_note,
  'code': Icons.code,
  'terminal': Icons.terminal,
  'folder': Icons.folder,
  'game': Icons.sports_esports,
  'chat': Icons.chat_bubble,
  'video': Icons.smart_display,
  'mail': Icons.mail,
  'settings': Icons.settings,
  'calculator': Icons.calculate,
  'files': Icons.description,
  'camera': Icons.photo_camera,
  'star': Icons.star,
  'apps': Icons.apps,
};

Color _parseColor(String hex, Color fallback) {
  final clean = hex.replaceFirst('#', '');
  final value = int.tryParse(clean.length == 6 ? 'FF$clean' : clean, radix: 16);
  return value == null ? fallback : Color(value);
}

class LauncherTab extends StatefulWidget {
  const LauncherTab({super.key, required this.conn});
  final PcConnection conn;

  @override
  State<LauncherTab> createState() => _LauncherTabState();
}

class _LauncherTabState extends State<LauncherTab> {
  List<Map<String, dynamic>> _buttons = [];
  String? _configPath;
  String? _error;
  bool _loading = true;
  ConnStatus? _lastStatus;

  @override
  void initState() {
    super.initState();
    widget.conn.addListener(_onConn);
    _onConn();
  }

  @override
  void dispose() {
    widget.conn.removeListener(_onConn);
    super.dispose();
  }

  /// Carga los botones cada vez que (re)conecta.
  void _onConn() {
    final status = widget.conn.status;
    if (status == ConnStatus.connected && _lastStatus != ConnStatus.connected) _load();
    _lastStatus = status;
  }

  Future<void> _load() async {
    try {
      final data = await widget.conn.request('launcher', 'list') as Map;
      if (!mounted) return;
      setState(() {
        _buttons = (data['buttons'] as List).cast<Map>().map((m) => m.cast<String, dynamic>()).toList();
        _configPath = data['config_path'] as String?;
        _error = null;
        _loading = false;
      });
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = e.toString();
          _loading = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return RefreshIndicator(
      onRefresh: _load,
      child: CustomScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        slivers: [
          if (_loading)
            const SliverFillRemaining(child: Center(child: CircularProgressIndicator()))
          else if (_error != null)
            SliverFillRemaining(
              child: Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Text(_error!, textAlign: TextAlign.center, style: const TextStyle(color: NexoColors.warning)),
                ),
              ),
            )
          else
            SliverPadding(
              padding: const EdgeInsets.all(16),
              sliver: SliverGrid(
                gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                  maxCrossAxisExtent: 140,
                  mainAxisSpacing: 12,
                  crossAxisSpacing: 12,
                  childAspectRatio: 0.95,
                ),
                delegate: SliverChildBuilderDelegate(
                  (context, i) => _LaunchButton(data: _buttons[i], conn: widget.conn),
                  childCount: _buttons.length,
                ),
              ),
            ),
          if (_configPath != null && _error == null)
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
                child: Text(
                  'Para cambiar estos botones editá en la PC:\n$_configPath\ny deslizá hacia abajo para refrescar.',
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: NexoColors.textDim, fontSize: 12),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _LaunchButton extends StatelessWidget {
  const _LaunchButton({required this.data, required this.conn});
  final Map<String, dynamic> data;
  final PcConnection conn;

  @override
  Widget build(BuildContext context) {
    final color = _parseColor(data['color'] as String? ?? '', NexoColors.primary);
    final name = data['name'] as String;
    return Material(
      color: NexoColors.surface,
      borderRadius: BorderRadius.circular(20),
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: () {
          HapticFeedback.mediumImpact();
          runAction(context, () => conn.request('launcher', 'run', {'id': data['id']}), ok: 'Abriendo $name…');
        },
        child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
          Container(
            width: 56,
            height: 56,
            decoration: BoxDecoration(color: color.withValues(alpha: 0.18), borderRadius: BorderRadius.circular(16)),
            child: Icon(_icons[data['icon']] ?? Icons.apps, color: color, size: 30),
          ),
          const SizedBox(height: 10),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6),
            child: Text(name,
                maxLines: 2,
                textAlign: TextAlign.center,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontWeight: FontWeight.w600)),
          ),
        ]),
      ),
    );
  }
}

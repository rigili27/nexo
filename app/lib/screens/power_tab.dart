import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/connection.dart';
import '../theme.dart';
import 'control_screen.dart';

class PowerTab extends StatelessWidget {
  const PowerTab({super.key, required this.conn});
  final PcConnection conn;

  Future<void> _power(BuildContext context, String action, String label, {bool confirm = true}) async {
    if (confirm) {
      final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          backgroundColor: NexoColors.surface,
          title: Text('¿$label la PC?'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancelar')),
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: NexoColors.danger),
              onPressed: () => Navigator.pop(ctx, true),
              child: Text(label),
            ),
          ],
        ),
      );
      if (ok != true) return;
    }
    HapticFeedback.heavyImpact();
    if (context.mounted) {
      await runAction(context, () => conn.request('system', 'power', {'action': action}), ok: '$label: listo');
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: conn,
      builder: (context, _) {
        final stats = (conn.system['stats'] as Map?)?.cast<String, dynamic>() ?? {};
        final cpu = (stats['cpu'] as num?)?.toDouble();
        final ram = (stats['ram'] as num?)?.toDouble();
        final temp = (stats['temp'] as num?)?.toDouble();
        final battery = (stats['battery'] as num?)?.toDouble();

        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            GridView.count(
              crossAxisCount: 2,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              mainAxisSpacing: 12,
              crossAxisSpacing: 12,
              childAspectRatio: 1.35,
              children: [
                _StatCard(icon: Icons.memory, label: 'CPU', value: cpu, unit: '%', max: 100),
                _StatCard(
                  icon: Icons.storage,
                  label: 'RAM',
                  value: ram,
                  unit: '%',
                  max: 100,
                  detail: stats['ram_total_gb'] != null ? '${stats['ram_used_gb']} / ${stats['ram_total_gb']} GB' : null,
                ),
                if (temp != null) _StatCard(icon: Icons.thermostat, label: 'Temperatura', value: temp, unit: '°C', max: 100),
                if (battery != null)
                  _StatCard(
                    icon: stats['charging'] == true ? Icons.battery_charging_full : Icons.battery_std,
                    label: 'Batería',
                    value: battery,
                    unit: '%',
                    max: 100,
                    invert: true,
                  ),
              ],
            ),
            const SizedBox(height: 24),
            const Padding(
              padding: EdgeInsets.only(left: 4, bottom: 8),
              child: Text('ENERGÍA',
                  style: TextStyle(color: NexoColors.textDim, fontSize: 12, letterSpacing: 1.2, fontWeight: FontWeight.w600)),
            ),
            GridView.count(
              crossAxisCount: 2,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              mainAxisSpacing: 12,
              crossAxisSpacing: 12,
              childAspectRatio: 1.8,
              children: [
                _PowerButton(icon: Icons.lock_outline, label: 'Bloquear', color: NexoColors.accent,
                    onTap: () => _power(context, 'lock', 'Bloquear', confirm: false)),
                _PowerButton(icon: Icons.bedtime_outlined, label: 'Suspender', color: NexoColors.primary,
                    onTap: () => _power(context, 'suspend', 'Suspender')),
                _PowerButton(icon: Icons.restart_alt, label: 'Reiniciar', color: NexoColors.warning,
                    onTap: () => _power(context, 'reboot', 'Reiniciar')),
                _PowerButton(icon: Icons.power_settings_new, label: 'Apagar', color: NexoColors.danger,
                    onTap: () => _power(context, 'shutdown', 'Apagar')),
              ],
            ),
            const SizedBox(height: 20),
            if (conn.hello.isNotEmpty)
              Text(
                '${conn.hello['os'] == 'windows' ? 'Windows' : 'Linux'} · agente v${conn.hello['version']} · ${conn.pc.host}',
                textAlign: TextAlign.center,
                style: const TextStyle(color: NexoColors.textDim, fontSize: 12),
              ),
          ],
        );
      },
    );
  }
}

class _StatCard extends StatelessWidget {
  const _StatCard({
    required this.icon,
    required this.label,
    required this.value,
    required this.unit,
    required this.max,
    this.detail,
    this.invert = false,
  });

  final IconData icon;
  final String label, unit;
  final double? value;
  final double max;
  final String? detail;
  final bool invert; // batería: bajo = malo

  Color _color(double ratio) {
    final r = invert ? 1 - ratio : ratio;
    if (r > 0.85) return NexoColors.danger;
    if (r > 0.65) return NexoColors.warning;
    return NexoColors.accent;
  }

  @override
  Widget build(BuildContext context) {
    final ratio = value == null ? 0.0 : (value! / max).clamp(0.0, 1.0);
    final color = _color(ratio);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Icon(icon, size: 18, color: NexoColors.textDim),
            const SizedBox(width: 6),
            Text(label, style: const TextStyle(color: NexoColors.textDim)),
          ]),
          const Spacer(),
          Text(value == null ? '--' : '${value!.round()}$unit',
              style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w800)),
          if (detail != null) Text(detail!, style: const TextStyle(color: NexoColors.textDim, fontSize: 11)),
          const SizedBox(height: 8),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: ratio,
              minHeight: 6,
              color: color,
              backgroundColor: NexoColors.surfaceHigh,
            ),
          ),
        ]),
      ),
    );
  }
}

class _PowerButton extends StatelessWidget {
  const _PowerButton({required this.icon, required this.label, required this.color, required this.onTap});
  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Material(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(20),
        child: InkWell(
          borderRadius: BorderRadius.circular(20),
          onTap: onTap,
          child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
            Icon(icon, color: color, size: 30),
            const SizedBox(height: 6),
            Text(label, style: TextStyle(color: color, fontWeight: FontWeight.w600)),
          ]),
        ),
      );
}

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/connection.dart';
import '../theme.dart';
import 'control_screen.dart';

class MediaTab extends StatefulWidget {
  const MediaTab({super.key, required this.conn});
  final PcConnection conn;

  @override
  State<MediaTab> createState() => _MediaTabState();
}

class _MediaTabState extends State<MediaTab> {
  double? _dragValue; // mientras se arrastra, manda el slider local
  Timer? _throttle;
  DateTime _lastLocalChange = DateTime(0);

  PcConnection get conn => widget.conn;

  void _setVolume(double v) {
    setState(() => _dragValue = v);
    _lastLocalChange = DateTime.now();
    if (_throttle?.isActive ?? false) return;
    _throttle = Timer(const Duration(milliseconds: 90), () {
      conn.send('system', 'set_volume', {'level': _dragValue!.round()});
    });
  }

  void _endVolume(double v) {
    _throttle?.cancel();
    conn.send('system', 'set_volume', {'level': v.round()});
    _lastLocalChange = DateTime.now();
    // se suelta el valor local cuando llegue el estado real de la PC
    Future.delayed(const Duration(milliseconds: 2500), () {
      if (mounted && DateTime.now().difference(_lastLocalChange).inMilliseconds >= 2400) {
        setState(() => _dragValue = null);
      }
    });
  }

  Future<void> _step(int delta) async {
    HapticFeedback.selectionClick();
    await runAction(context, () => conn.request('system', 'volume_step', {'delta': delta}));
    setState(() => _dragValue = null);
  }

  void _media(String command) {
    HapticFeedback.lightImpact();
    runAction(context, () => conn.request('system', 'media', {'command': command}));
  }

  @override
  void dispose() {
    _throttle?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: conn,
      builder: (context, _) {
        final sys = conn.system;
        final serverVol = (sys['volume'] as num?)?.toDouble();
        final muted = sys['muted'] == true;
        final volume = _dragValue ?? serverVol ?? 0;
        final playing = (sys['now_playing'] as Map?)?.cast<String, dynamic>();

        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Card(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 24, 20, 16),
                child: Column(children: [
                  Row(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.end, children: [
                    Text(serverVol == null && _dragValue == null ? '--' : '${volume.round()}',
                        style: TextStyle(
                            fontSize: 72,
                            fontWeight: FontWeight.w800,
                            height: 1,
                            color: muted ? NexoColors.textDim : Colors.white)),
                    const Padding(
                      padding: EdgeInsets.only(bottom: 10, left: 4),
                      child: Text('%', style: TextStyle(fontSize: 24, color: NexoColors.textDim)),
                    ),
                  ]),
                  const SizedBox(height: 4),
                  Text(muted ? 'Silenciado' : 'Volumen',
                      style: TextStyle(color: muted ? NexoColors.warning : NexoColors.textDim)),
                  const SizedBox(height: 12),
                  Slider(
                    value: volume.clamp(0, 100),
                    max: 100,
                    onChanged: serverVol == null ? null : _setVolume,
                    onChangeEnd: serverVol == null ? null : _endVolume,
                  ),
                  Row(mainAxisAlignment: MainAxisAlignment.spaceEvenly, children: [
                    _RoundButton(icon: Icons.volume_down, onTap: () => _step(-5)),
                    _RoundButton(
                      icon: muted ? Icons.volume_off : Icons.volume_mute,
                      color: muted ? NexoColors.warning : null,
                      onTap: () {
                        HapticFeedback.mediumImpact();
                        runAction(context, () => conn.request('system', 'toggle_mute'));
                      },
                    ),
                    _RoundButton(icon: Icons.volume_up, onTap: () => _step(5)),
                  ]),
                ]),
              ),
            ),
            const SizedBox(height: 16),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: Column(children: [
                  Row(children: [
                    Container(
                      width: 56,
                      height: 56,
                      decoration: BoxDecoration(
                        color: NexoColors.primary.withValues(alpha: 0.2),
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: const Icon(Icons.music_note, color: NexoColors.primary, size: 30),
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(
                          (playing?['title'] as String?)?.isNotEmpty == true
                              ? playing!['title'] as String
                              : 'Reproducción',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          (playing?['artist'] as String?)?.isNotEmpty == true
                              ? playing!['artist'] as String
                              : 'Controla Spotify, YouTube, VLC…',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(color: NexoColors.textDim),
                        ),
                      ]),
                    ),
                  ]),
                  const SizedBox(height: 20),
                  Row(mainAxisAlignment: MainAxisAlignment.spaceEvenly, children: [
                    _RoundButton(icon: Icons.skip_previous_rounded, onTap: () => _media('previous'), size: 60),
                    _RoundButton(
                      icon: playing?['status'] == 'playing' ? Icons.pause_rounded : Icons.play_arrow_rounded,
                      onTap: () => _media('play_pause'),
                      size: 80,
                      filled: true,
                    ),
                    _RoundButton(icon: Icons.skip_next_rounded, onTap: () => _media('next'), size: 60),
                  ]),
                ]),
              ),
            ),
          ],
        );
      },
    );
  }
}

class _RoundButton extends StatelessWidget {
  const _RoundButton({required this.icon, required this.onTap, this.size = 56, this.filled = false, this.color});
  final IconData icon;
  final VoidCallback onTap;
  final double size;
  final bool filled;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: filled ? NexoColors.primary : NexoColors.surfaceHigh,
      shape: const CircleBorder(),
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: SizedBox(
          width: size,
          height: size,
          child: Icon(icon, size: size * 0.5, color: color ?? Colors.white),
        ),
      ),
    );
  }
}

import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/connection.dart';
import '../theme.dart';
import 'control_screen.dart';

/// Touchpad: 1 dedo mueve, toque = clic, toque con 2 dedos = clic derecho,
/// arrastre con 2 dedos = scroll. Abajo, teclado y teclas especiales.
class TouchpadTab extends StatefulWidget {
  const TouchpadTab({super.key, required this.conn});
  final PcConnection conn;

  @override
  State<TouchpadTab> createState() => _TouchpadTabState();
}

class _TouchpadTabState extends State<TouchpadTab> {
  static const _tapMaxMs = 250;
  static const _tapMaxMove = 12.0;
  static const _scrollStep = 18.0;

  final _pointers = <int, Offset>{};
  int _maxPointers = 0;
  DateTime _downAt = DateTime(0);
  double _moved = 0;
  double _pendingDx = 0, _pendingDy = 0, _scrollAcc = 0;
  double _sensitivity = 1.6;
  Timer? _flush;
  final _text = TextEditingController();

  PcConnection get conn => widget.conn;

  @override
  void initState() {
    super.initState();
    // se agrupan los movimientos y se mandan a ~60 por segundo
    _flush = Timer.periodic(const Duration(milliseconds: 16), (_) {
      if (_pendingDx.abs() >= 1 || _pendingDy.abs() >= 1) {
        final dx = _pendingDx.truncateToDouble(), dy = _pendingDy.truncateToDouble();
        _pendingDx -= dx;
        _pendingDy -= dy;
        conn.send('input', 'move', {'dx': dx, 'dy': dy});
      }
    });
  }

  @override
  void dispose() {
    _flush?.cancel();
    _text.dispose();
    super.dispose();
  }

  void _onDown(PointerDownEvent e) {
    if (_pointers.isEmpty) {
      _downAt = DateTime.now();
      _moved = 0;
      _maxPointers = 0;
      _scrollAcc = 0;
    }
    _pointers[e.pointer] = e.position;
    _maxPointers = max(_maxPointers, _pointers.length);
  }

  void _onMove(PointerMoveEvent e) {
    if (!_pointers.containsKey(e.pointer)) return;
    _pointers[e.pointer] = e.position;
    final d = e.delta;
    _moved += d.distance;
    if (_pointers.length == 1) {
      final accel = 1 + min(d.distance / 12, 1.5); // más rápido = llega más lejos
      _pendingDx += d.dx * _sensitivity * accel;
      _pendingDy += d.dy * _sensitivity * accel;
    } else if (_pointers.length == 2) {
      _scrollAcc += d.dy / 2; // cada dedo aporta la mitad
      final notches = (_scrollAcc / _scrollStep).truncate();
      if (notches != 0) {
        _scrollAcc -= notches * _scrollStep;
        conn.send('input', 'scroll', {'dx': 0, 'dy': notches});
      }
    }
  }

  void _onUp(PointerEvent e) {
    _pointers.remove(e.pointer);
    if (_pointers.isNotEmpty) return;
    final quick = DateTime.now().difference(_downAt).inMilliseconds < _tapMaxMs;
    if (quick && _moved < _tapMaxMove) {
      _click(_maxPointers >= 2 ? 'right' : 'left');
    }
  }

  void _click(String button) {
    HapticFeedback.lightImpact();
    conn.send('input', 'click', {'button': button});
  }

  void _key(String key, [List<String> modifiers = const []]) {
    HapticFeedback.selectionClick();
    runAction(context, () => conn.request('input', 'key', {'key': key, 'modifiers': modifiers}));
  }

  void _sendText({bool enter = false}) {
    final text = _text.text;
    if (text.isEmpty && !enter) return;
    runAction(context, () async {
      if (text.isNotEmpty) await conn.request('input', 'type_text', {'text': text});
      if (enter) await conn.request('input', 'key', {'key': 'enter'});
    });
    _text.clear();
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(12),
      child: Column(children: [
        Expanded(
          child: Listener(
            onPointerDown: _onDown,
            onPointerMove: _onMove,
            onPointerUp: _onUp,
            onPointerCancel: _onUp,
            child: Container(
              decoration: BoxDecoration(
                color: NexoColors.surface,
                borderRadius: BorderRadius.circular(24),
                border: Border.all(color: NexoColors.surfaceHigh, width: 2),
              ),
              child: const Center(
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  Icon(Icons.touch_app_outlined, size: 40, color: NexoColors.textDim),
                  SizedBox(height: 8),
                  Text('1 dedo: mover · toque: clic\n2 dedos: scroll · toque: clic derecho',
                      textAlign: TextAlign.center, style: TextStyle(color: NexoColors.textDim)),
                ]),
              ),
            ),
          ),
        ),
        const SizedBox(height: 10),
        Row(children: [
          Expanded(child: _PadButton(label: 'Clic', onTap: () => _click('left'))),
          const SizedBox(width: 10),
          Expanded(child: _PadButton(label: 'Clic derecho', onTap: () => _click('right'))),
        ]),
        Row(children: [
          const Icon(Icons.speed, size: 18, color: NexoColors.textDim),
          Expanded(
            child: Slider(
              value: _sensitivity,
              min: 0.6,
              max: 3.5,
              onChanged: (v) => setState(() => _sensitivity = v),
            ),
          ),
        ]),
        SizedBox(
          height: 40,
          child: ListView(scrollDirection: Axis.horizontal, children: [
            for (final (label, key, mods) in const [
              ('Esc', 'esc', <String>[]),
              ('Tab', 'tab', <String>[]),
              ('⌫', 'backspace', <String>[]),
              ('↵', 'enter', <String>[]),
              ('←', 'left', <String>[]),
              ('↑', 'up', <String>[]),
              ('↓', 'down', <String>[]),
              ('→', 'right', <String>[]),
              ('Copiar', 'c', ['ctrl']),
              ('Pegar', 'v', ['ctrl']),
              ('Deshacer', 'z', ['ctrl']),
              ('Alt+Tab', 'tab', ['alt']),
              ('Pant. completa', 'f11', <String>[]),
            ])
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: ActionChip(
                  label: Text(label),
                  onPressed: () => _key(key, mods),
                  backgroundColor: NexoColors.surfaceHigh,
                  side: BorderSide.none,
                ),
              ),
          ]),
        ),
        const SizedBox(height: 8),
        TextField(
          controller: _text,
          textInputAction: TextInputAction.send,
          onSubmitted: (_) => _sendText(enter: true),
          decoration: InputDecoration(
            hintText: 'Escribir en la PC…',
            prefixIcon: const Icon(Icons.keyboard_outlined),
            suffixIcon: IconButton(icon: const Icon(Icons.send), onPressed: _sendText),
          ),
        ),
      ]),
    );
  }
}

class _PadButton extends StatelessWidget {
  const _PadButton({required this.label, required this.onTap});
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Material(
        color: NexoColors.surfaceHigh,
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: onTap,
          child: SizedBox(height: 52, child: Center(child: Text(label))),
        ),
      );
}

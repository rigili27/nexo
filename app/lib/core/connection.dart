import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

import 'api.dart';
import 'pc.dart';

enum ConnStatus { connecting, connected, disconnected, unauthorized }

/// Conexión WebSocket con una PC: pedidos con respuesta, envíos rápidos sin
/// respuesta (mouse) y estado que la PC empuja cada 2 segundos.
class PcConnection extends ChangeNotifier {
  PcConnection(this.pc);

  final SavedPc pc;
  ConnStatus status = ConnStatus.connecting;
  Map<String, dynamic> hello = {};
  Map<String, dynamic> state = {};

  WebSocketChannel? _channel;
  StreamSubscription? _sub;
  Timer? _retryTimer;
  int _retries = 0;
  int _nextId = 1;
  bool _disposed = false;
  final Map<int, Completer<dynamic>> _pending = {};

  Map<String, dynamic> get system => (state['system'] as Map?)?.cast<String, dynamic>() ?? {};

  Future<void> connect() async {
    if (_disposed) return;
    _retryTimer?.cancel();
    _setStatus(ConnStatus.connecting);
    final uri = Uri.parse(
        'ws://${pc.host}:${pc.port}/ws?token=${Uri.encodeQueryComponent(pc.token)}');
    try {
      final channel = WebSocketChannel.connect(uri);
      await channel.ready.timeout(const Duration(seconds: 5));
      _channel = channel;
      _sub = channel.stream.listen(_onMessage, onDone: _onDone, onError: (_) => _onDone());
    } catch (_) {
      _scheduleReconnect();
    }
  }

  void _onMessage(dynamic raw) {
    final msg = jsonDecode(raw as String) as Map<String, dynamic>;
    switch (msg['type']) {
      case 'hello':
        hello = (msg['data'] as Map).cast<String, dynamic>();
        _retries = 0;
        _setStatus(ConnStatus.connected);
      case 'state':
        state = (msg['data'] as Map).cast<String, dynamic>();
        notifyListeners();
      case 'result':
        final completer = _pending.remove(msg['id']);
        if (completer == null) return;
        if (msg['ok'] == true) {
          completer.complete(msg['data']);
        } else {
          completer.completeError(NexoError(msg['error']?.toString() ?? 'Error'));
        }
    }
  }

  void _onDone() {
    final code = _channel?.closeCode;
    _sub?.cancel();
    _channel = null;
    for (final c in _pending.values) {
      c.completeError(NexoError('Se cortó la conexión'));
    }
    _pending.clear();
    if (_disposed) return;
    if (code == 4401) {
      _setStatus(ConnStatus.unauthorized); // el token ya no sirve: hay que re-emparejar
    } else {
      _scheduleReconnect();
    }
  }

  void _scheduleReconnect() {
    if (_disposed) return;
    _setStatus(ConnStatus.disconnected);
    final delay = Duration(seconds: min(10, 1 << min(_retries, 4)));
    _retries++;
    _retryTimer = Timer(delay, connect);
  }

  void reconnectNow() {
    _retries = 0;
    connect();
  }

  /// Pedido con respuesta. Lanza [NexoError] si la PC devuelve un error.
  Future<dynamic> request(String module, String action, [Map<String, dynamic>? params]) {
    final channel = _channel;
    if (channel == null || status != ConnStatus.connected) {
      return Future.error(NexoError('No hay conexión con la PC'));
    }
    final id = _nextId++;
    final completer = Completer<dynamic>();
    _pending[id] = completer;
    channel.sink.add(jsonEncode(
        {'id': id, 'module': module, 'action': action, 'params': params ?? {}}));
    return completer.future.timeout(const Duration(seconds: 8), onTimeout: () {
      _pending.remove(id);
      throw NexoError('La PC no respondió');
    });
  }

  /// Envío rápido sin respuesta (p.ej. mover el mouse).
  void send(String module, String action, [Map<String, dynamic>? params]) {
    if (status != ConnStatus.connected) return;
    _channel?.sink.add(jsonEncode({'module': module, 'action': action, 'params': params ?? {}}));
  }

  void _setStatus(ConnStatus s) {
    if (_disposed) return;
    status = s;
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _retryTimer?.cancel();
    _sub?.cancel();
    _channel?.sink.close();
    super.dispose();
  }
}

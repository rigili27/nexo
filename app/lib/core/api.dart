import 'dart:convert';

import 'package:http/http.dart' as http;

import 'pc.dart';

class NexoError implements Exception {
  NexoError(this.message);
  final String message;
  @override
  String toString() => message;
}

/// Llamadas REST: comprobar la PC y emparejarse con PIN.
class NexoApi {
  static const _timeout = Duration(seconds: 4);

  static Uri _uri(String host, int port, String path) => Uri.parse('http://$host:$port$path');

  static Future<Map<String, dynamic>> health(String host, int port) async {
    try {
      final res = await http.get(_uri(host, port, '/health')).timeout(_timeout);
      final body = jsonDecode(res.body) as Map<String, dynamic>;
      if (body['app'] != 'nexo') throw NexoError('Eso no es un agente Nexo');
      return body;
    } on NexoError {
      rethrow;
    } catch (_) {
      throw NexoError('No pude conectar con $host:$port. ¿El agente está corriendo y '
          'están en la misma WiFi?');
    }
  }

  static Future<void> requestPin(String host, int port, String device) async {
    final res = await _post(host, port, '/pair/request', {'device': device});
    if (res.statusCode == 429) return; // ya hay un PIN reciente en pantalla
    if (res.statusCode != 200) throw NexoError('La PC rechazó el pedido (${res.statusCode})');
  }

  static Future<SavedPc> pair(String host, int port, String pin, String device) async {
    final res = await _post(host, port, '/pair', {'pin': pin, 'device': device});
    if (res.statusCode == 401) throw NexoError('PIN incorrecto o vencido');
    if (res.statusCode != 200) throw NexoError('Error al emparejar (${res.statusCode})');
    final b = jsonDecode(res.body) as Map<String, dynamic>;
    return SavedPc(
      id: b['id'] as String,
      name: b['name'] as String,
      os: b['os'] as String,
      host: host,
      port: port,
      token: b['token'] as String,
    );
  }

  static Future<http.Response> _post(String host, int port, String path, Map body) async {
    try {
      return await http
          .post(_uri(host, port, path),
              headers: {'Content-Type': 'application/json'}, body: jsonEncode(body))
          .timeout(_timeout);
    } catch (_) {
      throw NexoError('No pude conectar con $host:$port');
    }
  }
}

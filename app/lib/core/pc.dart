import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Una PC emparejada (el token se guarda cifrado en el teléfono).
class SavedPc {
  SavedPc({
    required this.id,
    required this.name,
    required this.os,
    required this.host,
    required this.port,
    required this.token,
  });

  final String id;
  String name;
  final String os;
  String host;
  int port;
  String token;

  bool get isWindows => os == 'windows';

  Map<String, dynamic> toJson() =>
      {'id': id, 'name': name, 'os': os, 'host': host, 'port': port, 'token': token};

  factory SavedPc.fromJson(Map<String, dynamic> j) => SavedPc(
        id: j['id'] as String,
        name: j['name'] as String,
        os: j['os'] as String? ?? 'linux',
        host: j['host'] as String,
        port: j['port'] as int? ?? 8765,
        token: j['token'] as String,
      );
}

class PcStore {
  static const _key = 'nexo_pcs';
  static const _storage = FlutterSecureStorage();

  static Future<List<SavedPc>> load() async {
    final raw = await _storage.read(key: _key);
    if (raw == null) return [];
    try {
      return (jsonDecode(raw) as List)
          .map((e) => SavedPc.fromJson(e as Map<String, dynamic>))
          .toList();
    } catch (_) {
      return [];
    }
  }

  static Future<void> _save(List<SavedPc> pcs) =>
      _storage.write(key: _key, value: jsonEncode(pcs.map((p) => p.toJson()).toList()));

  static Future<void> upsert(SavedPc pc) async {
    final pcs = await load();
    pcs.removeWhere((p) => p.id == pc.id);
    pcs.add(pc);
    await _save(pcs);
  }

  static Future<void> remove(String id) async {
    final pcs = await load();
    pcs.removeWhere((p) => p.id == id);
    await _save(pcs);
  }
}

import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:nsd/nsd.dart' as nsd;

/// Una PC con el agente Nexo encontrada en la red por mDNS.
class FoundPc {
  FoundPc({required this.id, required this.name, required this.os, required this.host, required this.port});
  final String id;
  final String name;
  final String os;
  final String host;
  final int port;
}

class PcDiscovery extends ChangeNotifier {
  nsd.Discovery? _discovery;
  final Map<String, FoundPc> _found = {};
  String? error;

  List<FoundPc> get found => _found.values.toList()..sort((a, b) => a.name.compareTo(b.name));

  FoundPc? byId(String id) => _found[id];

  Future<void> start() async {
    if (_discovery != null) return;
    try {
      _discovery = await nsd.startDiscovery('_nexo._tcp', ipLookupType: nsd.IpLookupType.v4);
      _discovery!.addServiceListener(_onService);
      error = null;
    } catch (e) {
      error = 'La búsqueda automática no está disponible: $e';
    }
    notifyListeners();
  }

  void _onService(nsd.Service service, nsd.ServiceStatus status) {
    final txt = service.txt ?? {};
    String read(String key) {
      final v = txt[key];
      return v == null ? '' : utf8.decode(v, allowMalformed: true);
    }

    final id = read('id');
    if (id.isEmpty) return;
    if (status == nsd.ServiceStatus.lost) {
      _found.remove(id);
    } else {
      final ipv4 = service.addresses?.where((a) => a.type == InternetAddressType.IPv4);
      final host = (ipv4 != null && ipv4.isNotEmpty) ? ipv4.first.address : service.host;
      if (host == null || service.port == null) return;
      final name = read('name');
      _found[id] = FoundPc(
        id: id,
        name: name.isNotEmpty ? name : (service.name ?? 'PC'),
        os: read('os'),
        host: host,
        port: service.port!,
      );
    }
    notifyListeners();
  }

  Future<void> stop() async {
    final d = _discovery;
    _discovery = null;
    if (d != null) await nsd.stopDiscovery(d);
  }

  @override
  void dispose() {
    stop();
    super.dispose();
  }
}

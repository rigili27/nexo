// Prueba la app contra un agente real.
// Correr el agente y después:
//   NEXO_PORT=8799 NEXO_LOG=/ruta/al/log flutter test test/integration_test.dart
// (NEXO_LOG es el archivo donde el agente escribe el PIN). Sin esas variables, se saltea.
import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:nexo/core/api.dart';
import 'package:nexo/core/connection.dart';

void main() {
  final port = int.tryParse(Platform.environment['NEXO_PORT'] ?? '');
  final logPath = Platform.environment['NEXO_LOG'];
  final skip = port == null || logPath == null ? 'definí NEXO_PORT y NEXO_LOG' : null;

  test('emparejar, conectar y controlar', () async {
    const host = '127.0.0.1';
    final health = await NexoApi.health(host, port!);
    expect(health['app'], 'nexo');

    await NexoApi.requestPin(host, port, 'flutter-test');
    await Future.delayed(const Duration(milliseconds: 500));
    final pin = RegExp(r'emparejamiento: (\d{6})')
        .allMatches(File(logPath!).readAsStringSync())
        .last
        .group(1)!;
    await expectLater(NexoApi.pair(host, port, '000000' == pin ? '111111' : '000000', 'x'),
        throwsA(isA<NexoError>()));
    final pc = await NexoApi.pair(host, port, pin, 'flutter-test');

    final conn = PcConnection(pc);
    final connected = Completer<void>();
    final gotState = Completer<void>();
    conn.addListener(() {
      if (conn.status == ConnStatus.connected && !connected.isCompleted) connected.complete();
      if (conn.system.containsKey('stats') && !gotState.isCompleted) gotState.complete();
    });
    await conn.connect();
    await connected.future.timeout(const Duration(seconds: 5));
    expect(conn.hello['modules'], contains('launcher'));

    final list = await conn.request('launcher', 'list') as Map;
    expect((list['buttons'] as List), isNotEmpty);

    final vol = (await conn.request('system', 'get_state') as Map)['volume'];
    if (vol != null) {
      final res = await conn.request('system', 'set_volume', {'level': vol}) as Map;
      expect(res['volume'], vol);
    }
    await expectLater(conn.request('launcher', 'run', {'id': 'no-existe'}), throwsA(isA<NexoError>()));

    await gotState.future.timeout(const Duration(seconds: 5));
    expect(conn.system['stats']['ram'], isA<num>());
    conn.dispose();

    // un token inválido termina en "unauthorized" (sin reintentos infinitos)
    pc.token = 'token-invalido';
    final bad = PcConnection(pc);
    final unauthorized = Completer<void>();
    bad.addListener(() {
      if (bad.status == ConnStatus.unauthorized && !unauthorized.isCompleted) unauthorized.complete();
    });
    await bad.connect();
    await unauthorized.future.timeout(const Duration(seconds: 5));
    bad.dispose();
  }, skip: skip);
}

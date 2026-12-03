import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:ota_update/ota_update.dart';
import 'package:package_info_plus/package_info_plus.dart';

/// Repo de GitHub donde Actions publica un Release por cada tag vX.Y.Z.
const githubRepo = 'rigili27/nexo';
const apkAssetName = 'nexo.apk';

class UpdateInfo {
  UpdateInfo({required this.version, required this.notes, required this.apkUrl, this.sha256});
  final String version;
  final String notes;
  final String apkUrl;
  final String? sha256;
}

class Updater {
  static Future<String> currentVersion() async => (await PackageInfo.fromPlatform()).version;

  /// Compara versiones "1.2.3". Devuelve > 0 si [a] es más nueva que [b].
  static int compareVersions(String a, String b) {
    List<int> parse(String v) => v
        .replaceFirst(RegExp(r'^v'), '')
        .split('+')
        .first
        .split('.')
        .map((p) => int.tryParse(p) ?? 0)
        .toList();
    final pa = parse(a), pb = parse(b);
    for (var i = 0; i < 3; i++) {
      final x = i < pa.length ? pa[i] : 0, y = i < pb.length ? pb[i] : 0;
      if (x != y) return x.compareTo(y);
    }
    return 0;
  }

  /// Consulta el último Release. Devuelve null si ya estás en la última versión.
  static Future<UpdateInfo?> check() async {
    final res = await http.get(
      Uri.parse('https://api.github.com/repos/$githubRepo/releases/latest'),
      headers: {'Accept': 'application/vnd.github+json', 'User-Agent': 'nexo-app'},
    ).timeout(const Duration(seconds: 8));
    if (res.statusCode == 404) return null; // todavía no hay releases (o el repo es privado)
    if (res.statusCode != 200) throw Exception('GitHub respondió ${res.statusCode}');

    final release = jsonDecode(res.body) as Map<String, dynamic>;
    final tag = release['tag_name'] as String? ?? '';
    final current = await currentVersion();
    if (compareVersions(tag, current) <= 0) return null;

    final assets = (release['assets'] as List).cast<Map<String, dynamic>>();
    final apk = assets.where((a) => a['name'] == apkAssetName).firstOrNull;
    if (apk == null) return null; // el release todavía se está subiendo
    final digest = apk['digest'] as String?; // "sha256:…" (GitHub lo calcula solo)
    return UpdateInfo(
      version: tag.replaceFirst('v', ''),
      notes: (release['body'] as String?)?.trim() ?? '',
      apkUrl: apk['browser_download_url'] as String,
      sha256: digest != null && digest.startsWith('sha256:') ? digest.substring(7) : null,
    );
  }

  /// Descarga el APK (verificando el SHA-256) y abre el instalador de Android.
  static Stream<OtaEvent> install(UpdateInfo info) => OtaUpdate().execute(
        info.apkUrl,
        destinationFilename: 'nexo-${info.version}.apk',
        sha256checksum: info.sha256,
      );
}

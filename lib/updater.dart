import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:package_info_plus/package_info_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import 'config.dart';

class UpdateInfo {
  UpdateInfo(this.version, this.url);
  final String version;
  final String url;
}

class Updater {
  static String currentVersion = '';

  static Future<void> init() async {
    try {
      currentVersion = (await PackageInfo.fromPlatform()).version;
    } catch (_) {}
  }

  static List<int> _parts(String v) =>
      v.replaceFirst(RegExp(r'^v'), '').split(RegExp(r'[.+-]')).map((p) => int.tryParse(p) ?? 0).toList();

  static bool isNewer(String remote, String local) {
    final a = _parts(remote), b = _parts(local);
    for (var i = 0; i < 3; i++) {
      final x = i < a.length ? a[i] : 0, y = i < b.length ? b[i] : 0;
      if (x != y) return x > y;
    }
    return false;
  }

  /// Новая версия или null, если обновлений нет. Бросает исключение без интернета.
  static Future<UpdateInfo?> check() async {
    final r = await http
        .get(Uri.parse('https://api.github.com/repos/${Config.githubRepo}/releases/latest'),
            headers: {'Accept': 'application/vnd.github+json'})
        .timeout(const Duration(seconds: 15));
    if (r.statusCode == 404) return null; // релизов ещё нет
    if (r.statusCode != 200) throw Exception('GitHub ${r.statusCode}');
    final j = jsonDecode(r.body) as Map<String, dynamic>;
    final tag = (j['tag_name'] ?? '') as String;
    if (tag.isEmpty || !isNewer(tag, currentVersion)) return null;
    final want = Platform.isWindows ? '.exe' : '.apk';
    String? url;
    for (final a in (j['assets'] as List? ?? const [])) {
      final name = ((a as Map)['name'] ?? '') as String;
      if (name.toLowerCase().endsWith(want)) url = a['browser_download_url'] as String?;
    }
    url ??= j['html_url'] as String?;
    if (url == null) return null;
    return UpdateInfo(tag.replaceFirst(RegExp(r'^v'), ''), url);
  }

  static Future<void> download(UpdateInfo info) =>
      launchUrl(Uri.parse(info.url), mode: LaunchMode.externalApplication);
}

import 'dart:io';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import 'app.dart';
import 'theme.dart';

const _channel = MethodChannel('merkbik/links');

/// Сайт ссылки без «www.» и «m.» — по нему запоминается выбор приложения.
String linkSite(Uri uri) {
  var h = uri.host.toLowerCase();
  for (final prefix in const ['www.', 'm.']) {
    if (h.startsWith(prefix)) h = h.substring(prefix.length);
  }
  return h;
}

/// Привести текст ссылки из заметки к адресу.
Uri? parseLink(String raw) {
  var u = raw;
  // Знаки препинания в конце ссылки к ней не относятся
  while (u.isNotEmpty && '.,;:!?)»"'.contains(u[u.length - 1])) {
    u = u.substring(0, u.length - 1);
  }
  if (!u.toLowerCase().startsWith('http')) u = 'https://$u';
  return Uri.tryParse(u);
}

Future<void> _fallback(Uri uri) async {
  try {
    await launchUrl(uri, mode: LaunchMode.externalApplication);
  } catch (_) {}
}

/// Открыть ссылку. На телефоне при первом нажатии спрашивает, чем открывать,
/// и запоминает ответ для этого сайта.
Future<void> openLink(BuildContext context, String raw) async {
  final uri = parseLink(raw);
  if (uri == null) return;
  if (!Platform.isAndroid) return _fallback(uri); // на ПК — браузер по умолчанию
  final url = uri.toString();
  final site = linkSite(uri);

  final saved = app.store.linkApps[site];
  if (saved != null) {
    try {
      if (await _channel.invokeMethod<bool>('open', {'url': url, 'package': saved}) == true) return;
    } catch (_) {}
    app.store.setLinkApp(site, null); // приложение удалили — спросим заново
  }

  List<Map<Object?, Object?>> apps = const [];
  try {
    apps = (await _channel.invokeListMethod<Map<Object?, Object?>>('handlers', {'url': url})) ?? const [];
  } catch (_) {}
  if (apps.isEmpty) return _fallback(uri);

  String? pkg;
  if (apps.length == 1) {
    pkg = apps.first['package'] as String?;
  } else {
    if (!context.mounted) return;
    pkg = await _choose(context, site, apps);
    if (pkg == null) return; // закрыл окно, ничего не выбрал
    app.store.setLinkApp(site, pkg);
  }
  try {
    if (pkg != null && await _channel.invokeMethod<bool>('open', {'url': url, 'package': pkg}) == true) return;
  } catch (_) {}
  await _fallback(uri);
}

Future<String?> _choose(BuildContext context, String site, List<Map<Object?, Object?>> apps) {
  final p = Palette.of(context);
  return showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    builder: (ctx) => SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(ctx).height * 0.7),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(8, 18, 8, 12),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Text('Чем открывать $site?', style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600)),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
              child: Text('Выбор запомнится для этого сайта. Сбросить его можно в настройках.',
                  style: TextStyle(fontSize: 13, color: p.muted, height: 1.4)),
            ),
            Flexible(
              child: ListView(shrinkWrap: true, children: [
                for (final a in apps)
                  ListTile(
                    leading: a['icon'] is Uint8List
                        ? Image.memory(a['icon']! as Uint8List, width: 36, height: 36, gaplessPlayback: true)
                        : Icon(Icons.apps_rounded, size: 36, color: p.muted),
                    title: Text((a['label'] ?? a['package'] ?? '') as String, style: const TextStyle(fontWeight: FontWeight.w600)),
                    onTap: () => Navigator.pop(ctx, a['package'] as String?),
                  ),
              ]),
            ),
          ]),
        ),
      ),
    ),
  );
}

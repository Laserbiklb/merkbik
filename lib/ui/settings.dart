import 'dart:io';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:permission_handler/permission_handler.dart';

import '../app.dart';
import '../config.dart';
import '../desktop.dart';
import '../store.dart';
import '../sync.dart';
import '../theme.dart';
import '../updater.dart';
import 'home.dart' show syncLabel;
import 'onboarding.dart';
import 'widgets.dart';

class SettingsPage extends StatefulWidget {
  const SettingsPage({super.key});

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> with WidgetsBindingObserver {
  bool? _notifOk;
  bool? _batteryOk;
  bool _changingCode = false;
  String _upd = 'idle'; // idle | checking | none | found | error
  UpdateInfo? _update;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _loadPermissions();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _loadPermissions();
  }

  Future<void> _loadPermissions() async {
    if (!Platform.isAndroid) return;
    try {
      final n = await app.reminder.notificationsAllowed();
      final b = await Permission.ignoreBatteryOptimizations.isGranted;
      if (mounted) {
        setState(() {
          _notifOk = n;
          _batteryOk = b;
        });
      }
    } catch (_) {}
  }

  Future<void> _askNotif() async {
    final ok = await app.reminder.requestPermission();
    if (!ok) await openAppSettings(); // уже отказано — открыть настройки Android
    await _loadPermissions();
  }

  Future<void> _askBattery() async {
    await Permission.ignoreBatteryOptimizations.request();
    await _loadPermissions();
  }

  Future<void> _pickTime() async {
    final m = app.store.settings.remindMinutes;
    final t = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: m ~/ 60, minute: m % 60),
      helpText: 'Время напоминания',
      builder: (ctx, child) => MediaQuery(data: MediaQuery.of(ctx).copyWith(alwaysUse24HourFormat: true), child: child!),
    );
    if (t != null) app.store.setRemindMinutes(t.hour * 60 + t.minute);
  }

  Future<void> _changeCode() async {
    if (!await confirm(context,
        title: 'Сменить код?', text: 'Старый код перестанет работать. На втором устройстве нужно будет ввести новый.', yes: 'Сменить')) {
      return;
    }
    setState(() => _changingCode = true);
    final err = await app.sync.changeCode();
    if (!mounted) return;
    setState(() => _changingCode = false);
    toast(context, err ?? 'Новый код готов. Введи его на втором устройстве.');
  }

  Future<void> _checkUpdate() async {
    setState(() => _upd = 'checking');
    try {
      final u = await Updater.check();
      if (!mounted) return;
      setState(() {
        _update = u;
        _upd = u == null ? 'none' : 'found';
      });
    } catch (_) {
      if (mounted) setState(() => _upd = 'error');
    }
  }

  Widget _title(String t) => Text(t, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600));
  Widget _sub(Palette p, String t, {Color? color}) => Text(t, style: TextStyle(fontSize: 13, color: color ?? p.muted, height: 1.4));

  Widget _segment(Palette p, List<(String, bool, VoidCallback)> options) {
    Widget opt((String, bool, VoidCallback) o) {
      final on = o.$2;
      return Expanded(
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          height: 44,
          decoration: BoxDecoration(color: on ? p.accent : Colors.transparent, borderRadius: BorderRadius.circular(11), boxShadow: on ? p.glow(p.accent) : null),
          child: Material(
            color: Colors.transparent,
            child: InkWell(
              borderRadius: BorderRadius.circular(11),
              onTap: o.$3,
              child: Center(
                child: Text(o.$1, textAlign: TextAlign.center, style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: on ? p.onAccent : p.muted)),
              ),
            ),
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(color: p.track, borderRadius: BorderRadius.circular(14)),
      child: Row(children: [for (final o in options) opt(o)]),
    );
  }

  Widget _permRow(Palette p, String label, bool? ok, VoidCallback onFix) => Row(children: [
        Expanded(child: Text(label, style: const TextStyle(fontSize: 14))),
        if (ok == true)
          Text('✓ включено', style: TextStyle(color: p.accent, fontWeight: FontWeight.w600, fontSize: 14))
        else if (ok == false)
          SizedBox(width: 120, child: NeonButton(label: 'Включить', height: 38, color: p.warn, onTap: onFix)),
      ]);

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return ListenableBuilder(
      listenable: Listenable.merge([app.store, app.sync]),
      builder: (context, _) {
        final store = app.store;
        final m = store.settings.remindMinutes;
        final time = '${(m ~/ 60).toString().padLeft(2, '0')}:${(m % 60).toString().padLeft(2, '0')}';
        final sysDark = MediaQuery.platformBrightnessOf(context) == Brightness.dark;
        final syncOk = app.sync.state == SyncState.idle;
        return Scaffold(
          body: SafeArea(
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 560),
                child: Column(children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(12, 12, 12, 8),
                    child: Row(children: [
                      IconBox(icon: Icons.arrow_back_ios_new_rounded, tooltip: 'Назад', bare: true, onTap: () => Navigator.of(context).maybePop()),
                      const SizedBox(width: 4),
                      const Text('Настройки', style: TextStyle(fontFamily: display, fontWeight: FontWeight.w500, fontSize: 20)),
                    ]),
                  ),
                  Expanded(
                    child: ListView(padding: const EdgeInsets.fromLTRB(20, 4, 20, 24), children: [
                      Panel(gap: 12, children: [
                        _title('Стиль'),
                        _segment(p, [
                          ('Флэт', store.style == AppStyle.flat, () => store.setStyle(AppStyle.flat)),
                          ('Неон', store.style == AppStyle.neon, () => store.setStyle(AppStyle.neon)),
                        ]),
                        _sub(p, store.style == AppStyle.flat ? 'Чистые цвета без свечения' : 'Неоновое свечение кнопок и надписей'),
                      ]),
                      const SizedBox(height: 12),
                      Panel(gap: 12, children: [
                        _title('Тема'),
                        _segment(p, [
                          ('Тёмная', store.theme == ThemeChoice.dark, () => store.setTheme(ThemeChoice.dark)),
                          ('Светлая', store.theme == ThemeChoice.light, () => store.setTheme(ThemeChoice.light)),
                          ('Как в системе', store.theme == ThemeChoice.system, () => store.setTheme(ThemeChoice.system)),
                        ]),
                        if (store.theme == ThemeChoice.system) _sub(p, 'Сейчас в системе: ${sysDark ? 'тёмная' : 'светлая'}.'),
                      ]),
                      const SizedBox(height: 12),
                      Panel(gap: 12, children: [
                        Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          _title('Напоминание раз в день'),
                          const SizedBox(height: 2),
                          _sub(p, 'Список незавершённых задач на телефон и ПК'),
                        ]),
                        Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                          IconBox(icon: Icons.remove_rounded, tooltip: 'На 30 минут раньше', onTap: () => store.setRemindMinutes(m - 30)),
                          InkWell(
                            borderRadius: BorderRadius.circular(12),
                            onTap: _pickTime,
                            child: Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                              child: Text(time, style: TextStyle(fontFamily: display, fontSize: 30, color: p.accent, shadows: p.textGlow(p.accent))),
                            ),
                          ),
                          IconBox(icon: Icons.add_rounded, tooltip: 'На 30 минут позже', onTap: () => store.setRemindMinutes(m + 30)),
                        ]),
                        NeonButton(label: 'Показать пример', onTap: app.reminder.showNow),
                      ]),
                      const SizedBox(height: 12),
                      Panel(children: [
                        _title('Код синхронизации'),
                        _sub(p, 'Введи его на втором устройстве. Не показывай никому и запиши где-нибудь: без кода данные не восстановить.'),
                        InkWell(
                          borderRadius: BorderRadius.circular(12),
                          onTap: () {
                            Clipboard.setData(ClipboardData(text: store.code ?? ''));
                            toast(context, 'Код скопирован');
                          },
                          child: Container(
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(borderRadius: BorderRadius.circular(12), border: Border.all(color: p.accent2)),
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text(store.code ?? '', style: TextStyle(fontFamily: display, fontSize: 18, letterSpacing: 1, color: p.accent2)),
                            ),
                          ),
                        ),
                        _sub(
                          p,
                          Config.syncConfigured ? '● ${syncLabel(app.sync)}' : '● Синхронизация ещё не подключена',
                          color: syncOk ? p.accent : (app.sync.state == SyncState.error || app.sync.state == SyncState.moved ? p.danger : p.muted),
                        ),
                        NeonButton(
                          label: 'Ввести код с другого устройства',
                          color: p.text,
                          onTap: () async {
                            final ok = await enterCode(context, note: 'Задачи и заметки с этого устройства добавятся к тем, что хранятся под этим кодом.');
                            if (ok && context.mounted) toast(context, 'Код принят, синхронизирую…');
                          },
                        ),
                        NeonButton(label: _changingCode ? 'Меняю код…' : 'Сменить код', color: p.danger, onTap: _changingCode ? null : _changeCode),
                      ]),
                      if (Platform.isAndroid) ...[
                        const SizedBox(height: 12),
                        Panel(children: [
                          _title('Разрешения'),
                          _permRow(p, 'Уведомления', _notifOk, _askNotif),
                          _permRow(p, 'Батарея без ограничений', _batteryOk, _askBattery),
                          _sub(p, 'Нужно, чтобы Android не «усыплял» ежедневное напоминание'),
                        ]),
                      ],
                      if (Platform.isAndroid) ...[
                        const SizedBox(height: 12),
                        Panel(children: [
                          _title('Ссылки'),
                          _sub(
                            p,
                            store.linkApps.isEmpty
                                ? 'При первом нажатии на ссылку приложение спросит, чем её открывать, и запомнит ответ для этого сайта.'
                                : 'Запомнено: ${store.linkApps.keys.join(', ')}',
                          ),
                          if (store.linkApps.isNotEmpty)
                            NeonButton(
                              label: 'Сбросить выбор приложений',
                              color: p.text,
                              onTap: () {
                                store.clearLinkApps();
                                toast(context, 'Сброшено — при следующем нажатии спрошу снова');
                              },
                            ),
                        ]),
                      ],
                      if (Desktop.isDesktop) ...[
                        const SizedBox(height: 12),
                        Panel(children: [
                          Row(children: [
                            Expanded(child: _title('Запускать с Windows')),
                            Switch(
                              value: Desktop.instance.autostart,
                              activeThumbColor: p.accent,
                              onChanged: (v) async {
                                await Desktop.instance.setAutostart(v);
                                if (mounted) setState(() {});
                              },
                            ),
                          ]),
                          _sub(p, 'Программа живёт в трее, чтобы напоминание приходило и при закрытом окне. Крестик прячет окно, «Выход» — в меню значка.'),
                        ]),
                      ],
                      const SizedBox(height: 12),
                      Panel(children: [
                        Row(children: [
                          Expanded(child: _title('Обновления')),
                          _sub(p, 'версия ${Updater.currentVersion}'),
                        ]),
                        if (_upd == 'found' && _update != null) ...[
                          Text('Есть новая версия ${_update!.version}', style: const TextStyle(fontSize: 14)),
                          NeonButton(label: 'Скачать и установить', filled: true, onTap: () => Updater.download(_update!)),
                        ] else
                          NeonButton(
                            label: switch (_upd) {
                              'checking' => 'Проверяю…',
                              'none' => 'У тебя последняя версия',
                              'error' => 'Нет сети — попробовать ещё раз',
                              _ => 'Проверить обновления',
                            },
                            onTap: _upd == 'checking' ? null : _checkUpdate,
                          ),
                        _sub(p, 'Проверяется само при каждом запуске'),
                      ]),
                    ]),
                  ),
                ]),
              ),
            ),
          ),
        );
      },
    );
  }
}

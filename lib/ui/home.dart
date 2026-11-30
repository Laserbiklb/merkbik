import 'dart:io';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:permission_handler/permission_handler.dart';

import '../app.dart';
import '../desktop.dart';
import '../sync.dart';
import '../theme.dart';
import '../updater.dart';
import 'notes.dart';
import 'onboarding.dart';
import 'settings.dart';
import 'tasks.dart';
import 'widgets.dart';

String syncLabel(SyncService s) => switch (s.state) {
      SyncState.off => 'Синхронизация не подключена',
      SyncState.idle => 'Синхронизировано',
      SyncState.syncing => 'Синхронизация…',
      SyncState.offline => 'Нет сети — правки отправятся позже',
      SyncState.error => s.errorText ?? 'Ошибка синхронизации',
      SyncState.moved => 'Код сменили — введи новый',
    };

/// Главный экран: вкладки «Задачи» и «Заметки».
class Home extends StatefulWidget {
  const Home({super.key});

  @override
  State<Home> createState() => _HomeState();
}

class _HomeState extends State<Home> with WidgetsBindingObserver {
  int _tab = 0;
  bool _searching = false;
  final _search = TextEditingController();
  final _searchFocus = FocusNode();
  final _quickFocus = FocusNode();
  UpdateInfo? _update;

  String get _query => _searching ? _search.text.trim().toLowerCase() : '';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    Desktop.onNewTask = () {
      setState(() => _tab = 0);
      WidgetsBinding.instance.addPostFrameCallback((_) => _quickFocus.requestFocus());
    };
    _firstRunPermissions();
    Updater.check().then((u) {
      if (mounted && u != null) setState(() => _update = u);
    }).catchError((_) {});
  }

  /// Первый запуск на телефоне: уведомления и работа без ограничений батареи.
  Future<void> _firstRunPermissions() async {
    if (!Platform.isAndroid || app.store.permsAsked) return;
    app.store.setPermsAsked();
    try {
      await app.reminder.requestPermission();
      if (!await Permission.ignoreBatteryOptimizations.isGranted) {
        await Permission.ignoreBatteryOptimizations.request();
      }
    } catch (_) {}
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    Desktop.onNewTask = null;
    _search.dispose();
    _searchFocus.dispose();
    _quickFocus.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (Desktop.isDesktop) return; // на ПК фокус окна отслеживается отдельно
    if (state == AppLifecycleState.resumed) {
      app.sync.foreground = true;
      app.sync.syncNow();
      app.reminder.reschedule();
    } else if (state == AppLifecycleState.paused) {
      app.sync.foreground = false;
      app.store.saveNow();
    }
  }

  void _openSearch() {
    setState(() => _searching = true);
    WidgetsBinding.instance.addPostFrameCallback((_) => _searchFocus.requestFocus());
  }

  void _closeSearch() => setState(() {
        _searching = false;
        _search.clear();
      });

  void _openSettings() => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const SettingsPage()));

  Widget _logo(Palette p, {double size = 26}) => Text(
        'Merkbik',
        style: TextStyle(fontFamily: display, fontWeight: FontWeight.w700, fontSize: size, letterSpacing: -0.5, color: p.accent, shadows: p.textGlow(p.accent)),
      );

  Widget _searchField(Palette p) => TextField(
        controller: _search,
        focusNode: _searchFocus,
        onChanged: (_) => setState(() {}),
        style: const TextStyle(fontSize: 15),
        decoration: fieldDecoration(p, 'Искать в задачах и заметках…', active: true).copyWith(
          contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
          isDense: true,
        ),
      );

  Widget _banners(Palette p) {
    final s = app.sync;
    final items = <Widget>[];
    if (s.state == SyncState.moved) {
      items.add(_banner(p, p.danger, 'Код синхронизации сменили на другом устройстве.', 'Ввести новый', () => enterCode(context)));
    } else if (s.state == SyncState.error) {
      items.add(_banner(p, p.warn, syncLabel(s), 'Повторить', s.syncNow));
    }
    final u = _update;
    if (u != null) {
      items.add(_banner(p, p.accent, 'Есть новая версия ${u.version}', 'Скачать', () => Updater.download(u)));
    }
    return Column(children: items);
  }

  Widget _banner(Palette p, Color c, String text, String action, VoidCallback onTap) => Container(
        margin: const EdgeInsets.fromLTRB(20, 0, 20, 10),
        padding: const EdgeInsets.fromLTRB(14, 6, 6, 6),
        decoration: BoxDecoration(borderRadius: BorderRadius.circular(14), border: Border.all(color: c), color: p.surface),
        child: Row(children: [
          Expanded(child: Text(text, style: const TextStyle(fontSize: 14, height: 1.3))),
          TextButton(onPressed: onTap, child: Text(action, style: TextStyle(color: c, fontWeight: FontWeight.w700))),
        ]),
      );

  Widget _tabButton(Palette p, String label, int index) {
    final on = _tab == index;
    return Expanded(
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () => setState(() => _tab = index),
        child: SizedBox(
          height: 44,
          child: Center(
            child: AnimatedDefaultTextStyle(
              duration: const Duration(milliseconds: 220),
              style: TextStyle(fontFamily: 'Inter', fontSize: 15, fontWeight: FontWeight.w600, color: on ? p.onAccent : p.muted),
              child: Text(label),
            ),
          ),
        ),
      ),
    );
  }

  /// Переключатель вкладок: подсветка плавно переезжает.
  Widget _tabs(Palette p, int openCount, int notesCount) => Container(
        margin: const EdgeInsets.fromLTRB(20, 0, 20, 12),
        padding: const EdgeInsets.all(4),
        decoration: BoxDecoration(color: p.surface, borderRadius: BorderRadius.circular(16), border: Border.all(color: p.border)),
        child: Stack(children: [
          Positioned.fill(
            child: AnimatedAlign(
              duration: const Duration(milliseconds: 260),
              curve: Curves.easeOutCubic,
              alignment: _tab == 0 ? Alignment.centerLeft : Alignment.centerRight,
              child: FractionallySizedBox(
                widthFactor: 0.5,
                heightFactor: 1,
                child: DecoratedBox(
                  decoration: BoxDecoration(color: p.accent, borderRadius: BorderRadius.circular(12), boxShadow: p.glow(p.accent)),
                ),
              ),
            ),
          ),
          Material(
            color: Colors.transparent,
            child: Row(children: [_tabButton(p, 'Задачи · $openCount', 0), _tabButton(p, 'Заметки · $notesCount', 1)]),
          ),
        ]),
      );

  Widget _body() => AnimatedSwitcher(
        duration: const Duration(milliseconds: 240),
        switchInCurve: Curves.easeOutCubic,
        switchOutCurve: Curves.easeInCubic,
        transitionBuilder: (child, animation) => FadeTransition(
          opacity: animation,
          child: SlideTransition(
            position: Tween(begin: Offset(child.key == const ValueKey(0) ? -0.04 : 0.04, 0), end: Offset.zero).animate(animation),
            child: child,
          ),
        ),
        child: KeyedSubtree(
          key: ValueKey(_tab),
          child: _tab == 0 ? TasksView(query: _query, quickFocus: _quickFocus) : NotesView(query: _query),
        ),
      );

  Widget _narrow(Palette p, int openCount, int notesCount) => Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 12),
          child: _searching
              ? Row(children: [
                  Expanded(child: _searchField(p)),
                  const SizedBox(width: 8),
                  IconBox(icon: Icons.close_rounded, tooltip: 'Закрыть поиск', onTap: _closeSearch),
                ])
              : Row(children: [
                  _logo(p),
                  const Spacer(),
                  IconBox(icon: Icons.search_rounded, tooltip: 'Поиск', onTap: _openSearch),
                  const SizedBox(width: 8),
                  IconBox(icon: Icons.settings_outlined, tooltip: 'Настройки', onTap: _openSettings),
                ]),
        ),
        _tabs(p, openCount, notesCount),
        _banners(p),
        Expanded(child: _body()),
      ]);

  Widget _sideItem(Palette p, String label, int index) {
    final on = _tab == index;
    return AnimatedContainer(
      duration: const Duration(milliseconds: 220),
      height: 44,
      margin: const EdgeInsets.only(bottom: 8),
      decoration: BoxDecoration(
        color: on ? p.accent : Colors.transparent,
        borderRadius: BorderRadius.circular(12),
        boxShadow: on ? p.glow(p.accent) : null,
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: () => setState(() => _tab = index),
          child: Align(
            alignment: Alignment.centerLeft,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14),
              child: Text(label, style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: on ? p.onAccent : p.muted)),
            ),
          ),
        ),
      ),
    );
  }

  Widget _wide(Palette p, int openCount, int notesCount) => Row(children: [
        Container(
          width: 250,
          padding: const EdgeInsets.fromLTRB(16, 24, 16, 16),
          decoration: BoxDecoration(border: Border(right: BorderSide(color: p.border))),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Padding(padding: const EdgeInsets.only(left: 8, bottom: 18), child: _logo(p)),
            _searchField(p),
            const SizedBox(height: 16),
            _sideItem(p, 'Задачи · $openCount', 0),
            _sideItem(p, 'Заметки · $notesCount', 1),
            const Spacer(),
            NeonButton(label: 'Настройки', color: p.muted, onTap: _openSettings),
            const SizedBox(height: 10),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6),
              child: Text('● ${syncLabel(app.sync)}',
                  style: TextStyle(fontSize: 12, color: app.sync.state == SyncState.idle ? p.accent : p.muted, height: 1.3)),
            ),
          ]),
        ),
        Expanded(
          child: Column(children: [
            const SizedBox(height: 20),
            _banners(p),
            Expanded(
              child: _tab == 0
                  ? Center(child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 760), child: _body()))
                  : _body(),
            ),
          ]),
        ),
      ]);

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return ListenableBuilder(
      listenable: Listenable.merge([app.store, app.sync]),
      builder: (context, _) {
        final wide = MediaQuery.sizeOf(context).width >= 820;
        if (wide && !_searching) _searching = true; // на широком экране поиск всегда виден
        final openCount = app.store.openTasks.length;
        final notesCount = app.store.notes.where((n) => !n.isEmpty).length;
        return CallbackShortcuts(
          bindings: {
            const SingleActivator(LogicalKeyboardKey.keyF, control: true): () {
              _openSearch();
            },
            const SingleActivator(LogicalKeyboardKey.keyN, control: true): () {
              setState(() => _tab = 0);
              _quickFocus.requestFocus();
            },
          },
          child: Focus(
            autofocus: true,
            child: Scaffold(
              body: SafeArea(child: wide ? _wide(p, openCount, notesCount) : _narrow(p, openCount, notesCount)),
            ),
          ),
        );
      },
    );
  }
}

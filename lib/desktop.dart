import 'dart:async';
import 'dart:ffi' hide Size;
import 'dart:ui' show Size;
import 'dart:io';

import 'package:ffi/ffi.dart';
import 'package:flutter/foundation.dart';
import 'package:launch_at_startup/launch_at_startup.dart';
import 'package:tray_manager/tray_manager.dart';
import 'package:window_manager/window_manager.dart';

/// Всё, что относится только к Windows: окно, трей, автозапуск, звук.
class Desktop with TrayListener, WindowListener {
  Desktop._();
  static final Desktop instance = Desktop._();

  static bool get isDesktop => !kIsWeb && Platform.isWindows;

  /// Нажали «Новая задача» в трее.
  static VoidCallback? onNewTask;

  /// Окно получило/потеряло фокус.
  static ValueChanged<bool>? onFocus;

  static RandomAccessFile? _lock;
  static File? _showFlag;
  bool autostart = false;

  /// Вторая копия программы? Тогда просим первую показать окно и выходим.
  static Future<bool> isSecondInstance(Directory dir) async {
    _showFlag = File('${dir.path}${Platform.pathSeparator}show.flag');
    try {
      final f = File('${dir.path}${Platform.pathSeparator}merkbik.lock');
      _lock = await f.open(mode: FileMode.write);
      await _lock!.lock(FileLock.exclusive);
      return false;
    } catch (_) {
      try {
        await _showFlag!.writeAsString('1');
      } catch (_) {}
      return true;
    }
  }

  Future<void> init({required bool hidden}) async {
    await windowManager.ensureInitialized();
    const options = WindowOptions(
      size: Size(1100, 740),
      minimumSize: Size(420, 560),
      center: true,
      title: 'Merkbik',
    );
    await windowManager.waitUntilReadyToShow(options, () async {
      await windowManager.setPreventClose(true);
      if (!hidden) {
        await windowManager.show();
        await windowManager.focus();
      } else {
        await windowManager.hide();
      }
    });
    windowManager.addListener(this);

    try {
      launchAtStartup.setup(appName: 'Merkbik', appPath: Platform.resolvedExecutable, args: ['--autostart']);
      autostart = await launchAtStartup.isEnabled();
    } catch (_) {}

    try {
      await trayManager.setIcon('assets/icon/tray.ico');
      await trayManager.setToolTip('Merkbik');
      trayManager.addListener(this);
      await _buildMenu();
    } catch (_) {}

    // Вторая копия просит показать окно
    Timer.periodic(const Duration(seconds: 1), (_) async {
      final flag = _showFlag;
      if (flag != null && flag.existsSync()) {
        try {
          flag.deleteSync();
        } catch (_) {}
        await showWindow();
      }
    });
  }

  Future<void> _buildMenu() => trayManager.setContextMenu(Menu(items: [
        MenuItem(key: 'new', label: 'Новая задача'),
        MenuItem(key: 'open', label: 'Открыть Merkbik'),
        MenuItem.separator(),
        MenuItem.checkbox(key: 'autostart', label: 'Запускать с Windows', checked: autostart),
        MenuItem.separator(),
        MenuItem(key: 'exit', label: 'Выход'),
      ]));

  Future<void> setAutostart(bool on) async {
    try {
      on ? await launchAtStartup.enable() : await launchAtStartup.disable();
      autostart = await launchAtStartup.isEnabled();
      await _buildMenu();
    } catch (_) {}
  }

  static Future<void> showWindow() async {
    if (!isDesktop) return;
    await windowManager.show();
    if (await windowManager.isMinimized()) await windowManager.restore();
    await windowManager.focus();
  }

  static Future<void> quit() async {
    try {
      await trayManager.destroy();
    } catch (_) {}
    await windowManager.setPreventClose(false);
    await windowManager.destroy();
  }

  @override
  void onTrayIconMouseDown() => showWindow();

  @override
  void onTrayIconRightMouseDown() => trayManager.popUpContextMenu();

  @override
  void onTrayMenuItemClick(MenuItem menuItem) async {
    switch (menuItem.key) {
      case 'new':
        await showWindow();
        onNewTask?.call();
      case 'open':
        await showWindow();
      case 'autostart':
        await setAutostart(!autostart);
      case 'exit':
        await quit();
    }
  }

  @override
  void onWindowClose() async {
    // Крестик прячет окно в трей — так уведомления продолжают приходить
    await windowManager.hide();
  }

  @override
  void onWindowFocus() => onFocus?.call(true);

  @override
  void onWindowBlur() => onFocus?.call(false);

  /// Звук «Пинг» для уведомления на Windows.
  static void playPing() {
    if (!isDesktop) return;
    try {
      final exeDir = File(Platform.resolvedExecutable).parent.path;
      final path = '$exeDir\\data\\flutter_assets\\assets\\ping.wav';
      final winmm = DynamicLibrary.open('winmm.dll');
      final play = winmm.lookupFunction<Int32 Function(Pointer<Utf16>, IntPtr, Uint32),
          int Function(Pointer<Utf16>, int, int)>('PlaySoundW');
      final p = path.toNativeUtf16();
      play(p, 0, 0x00020000 | 0x0001 | 0x0002); // SND_FILENAME | SND_ASYNC | SND_NODEFAULT
      Timer(const Duration(seconds: 3), () => calloc.free(p));
    } catch (_) {}
  }
}

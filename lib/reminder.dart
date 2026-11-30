import 'dart:async';
import 'dart:io';
import 'dart:ui' show Color;

import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:local_notifier/local_notifier.dart';
import 'package:timezone/data/latest_all.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

import 'desktop.dart';
import 'store.dart';

String _plural(int n) {
  final a = n % 10, b = n % 100;
  if (a == 1 && b != 11) return 'задача';
  if (a >= 2 && a <= 4 && (b < 12 || b > 14)) return 'задачи';
  return 'задач';
}

/// Текст ежедневного напоминания или null, если задач нет.
({String title, String body})? reminderText(Store store) {
  final open = store.openTasks;
  if (open.isEmpty) return null;
  final names = open.take(3).map((t) => t.text).join(', ');
  return (title: 'У тебя ${open.length} ${_plural(open.length)}', body: open.length > 3 ? '$names…' : names);
}

/// Ежедневное напоминание: на Android — по расписанию системы, на Windows — таймер в трее.
class Reminder {
  Reminder(this.store);

  final Store store;
  final _fln = FlutterLocalNotificationsPlugin();
  Timer? _debounce;
  Timer? _winTimer;
  bool _ready = false;

  static const _details = NotificationDetails(
    android: AndroidNotificationDetails(
      'daily_ping',
      'Ежедневное напоминание',
      channelDescription: 'Список незавершённых задач раз в день',
      importance: Importance.high,
      priority: Priority.high,
      playSound: true,
      sound: RawResourceAndroidNotificationSound('ping'),
      color: Color(0xFF2EE6D6),
      styleInformation: BigTextStyleInformation(''),
    ),
  );

  AndroidFlutterLocalNotificationsPlugin? get _android =>
      _fln.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();

  Future<void> init() async {
    try {
      if (Platform.isAndroid) {
        tzdata.initializeTimeZones();
        try {
          tz.setLocalLocation(tz.getLocation((await FlutterTimezone.getLocalTimezone()).identifier));
        } catch (_) {}
        await _fln.initialize(
          settings: const InitializationSettings(android: AndroidInitializationSettings('ic_notif')),
        );
        _ready = true;
        await reschedule();
      } else if (Platform.isWindows) {
        await localNotifier.setup(appName: 'Merkbik', shortcutPolicy: ShortcutPolicy.requireCreate);
        _ready = true;
        _winTimer = Timer.periodic(const Duration(seconds: 20), (_) => _winCheck());
      }
    } catch (_) {}
  }

  void dispose() {
    _winTimer?.cancel();
    _debounce?.cancel();
  }

  /// После правок задач — обновить текст запланированного напоминания.
  void changed() {
    if (!Platform.isAndroid) return;
    _debounce?.cancel();
    _debounce = Timer(const Duration(seconds: 1), reschedule);
  }

  Future<bool> notificationsAllowed() async {
    if (!Platform.isAndroid) return true;
    return await _android?.areNotificationsEnabled() ?? false;
  }

  Future<bool> requestPermission() async {
    if (!Platform.isAndroid) return true;
    final ok = await _android?.requestNotificationsPermission() ?? false;
    if (ok) await reschedule();
    return ok;
  }

  Future<void> reschedule() async {
    if (!_ready || !Platform.isAndroid) return;
    try {
      await _fln.cancel(id: 1);
      final text = reminderText(store);
      if (text == null) return;
      final m = store.settings.remindMinutes;
      final now = tz.TZDateTime.now(tz.local);
      var at = tz.TZDateTime(tz.local, now.year, now.month, now.day, m ~/ 60, m % 60);
      if (!at.isAfter(now)) at = at.add(const Duration(days: 1));
      final exact = await _android?.canScheduleExactNotifications() ?? false;
      await _fln.zonedSchedule(
        id: 1,
        title: text.title,
        body: text.body,
        scheduledDate: at,
        notificationDetails: _details,
        androidScheduleMode: exact ? AndroidScheduleMode.exactAllowWhileIdle : AndroidScheduleMode.inexactAllowWhileIdle,
        matchDateTimeComponents: DateTimeComponents.time,
      );
    } catch (_) {}
  }

  /// Показать напоминание прямо сейчас («Показать пример»).
  Future<void> showNow() async {
    final text = reminderText(store) ?? (title: 'Все задачи выполнены', body: 'Можно отдыхать');
    try {
      if (Platform.isAndroid) {
        await _fln.show(id: 2, title: text.title, body: text.body, notificationDetails: _details);
      } else if (Platform.isWindows) {
        await _winShow(text.title, text.body);
      }
    } catch (_) {}
  }

  Future<void> _winShow(String title, String body) async {
    final n = LocalNotification(title: title, body: body, silent: true);
    n.onClick = Desktop.showWindow;
    await n.show();
    Desktop.playPing();
  }

  void _winCheck() {
    final now = DateTime.now();
    final day = '${now.year}-${now.month}-${now.day}';
    if (store.lastReminderDay == day) return;
    final passed = now.hour * 60 + now.minute - store.settings.remindMinutes;
    if (passed < 0 || passed > 30) return; // опоздали больше чем на полчаса — сегодня пропускаем
    store.setLastReminderDay(day);
    final text = reminderText(store);
    if (text != null) _winShow(text.title, text.body);
  }
}

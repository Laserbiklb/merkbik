import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';

import 'models.dart';

enum ThemeChoice { dark, light, system }

enum AppStyle { flat, neon }

/// Все данные приложения: задачи, заметки, настройки. Хранит их в файле на устройстве.
class Store extends ChangeNotifier {
  Store(this._file);

  final File? _file; // null в тестах
  final Map<String, Task> _tasks = {};
  final Map<String, Note> _notes = {};
  SharedSettings settings = SharedSettings(u: 0);

  // Локальные настройки устройства
  String? code;
  ThemeChoice theme = ThemeChoice.dark;
  AppStyle style = AppStyle.flat;
  String? cursor; // отметка последней синхронизации (время сервера)
  bool moved = false; // код сменили на другом устройстве
  String lastReminderDay = '';
  bool autostartAsked = false;
  bool permsAsked = false;

  /// Чем открывать ссылки: сайт -> приложение (только на этом устройстве).
  final Map<String, String> linkApps = {};

  /// Вызывается после любой правки пользователя.
  VoidCallback? onLocalChange;

  Timer? _saveTimer;

  static Future<Store> load(File file) async {
    final s = Store(file);
    try {
      if (await file.exists()) {
        s._read(jsonDecode(await file.readAsString()) as Map<String, dynamic>);
      } else {
        final bak = File('${file.path}.bak');
        if (await bak.exists()) {
          s._read(jsonDecode(await bak.readAsString()) as Map<String, dynamic>);
        }
      }
    } catch (_) {
      try {
        final bak = File('${file.path}.bak');
        if (await bak.exists()) {
          s._read(jsonDecode(await bak.readAsString()) as Map<String, dynamic>);
        }
      } catch (_) {}
    }
    return s;
  }

  void _read(Map<String, dynamic> j) {
    code = j['code'] as String?;
    theme = ThemeChoice.values.firstWhere((t) => t.name == j['theme'], orElse: () => ThemeChoice.dark);
    style = AppStyle.values.firstWhere((t) => t.name == j['style'], orElse: () => AppStyle.flat);
    cursor = j['cursor'] as String?;
    moved = j['moved'] == true;
    lastReminderDay = (j['lastReminderDay'] ?? '') as String;
    autostartAsked = j['autostartAsked'] == true;
    permsAsked = j['permsAsked'] == true;
    (j['linkApps'] as Map?)?.forEach((k, v) => linkApps['$k'] = '$v');
    for (final raw in (j['items'] as List? ?? const [])) {
      final m = Map<String, dynamic>.from(raw as Map);
      final it = Item.fromJson(m);
      if (it == null) continue;
      it.dirty = m['dirty'] == true;
      _put(it);
    }
  }

  void _put(Item it) {
    if (it is Task) {
      _tasks[it.id] = it;
    } else if (it is Note) {
      _notes[it.id] = it;
    } else if (it is SharedSettings) {
      settings = it;
    }
  }

  Map<String, dynamic> _dump() => {
        'code': code,
        'theme': theme.name,
        'style': style.name,
        'cursor': cursor,
        'moved': moved,
        'lastReminderDay': lastReminderDay,
        'autostartAsked': autostartAsked,
        'permsAsked': permsAsked,
        'linkApps': linkApps,
        'items': [
          for (final it in allItems) {...it.toJson(), if (it.dirty) 'dirty': true},
        ],
      };

  Iterable<Item> get allItems sync* {
    yield* _tasks.values;
    yield* _notes.values;
    if (settings.u > 0) yield settings;
  }

  void scheduleSave() {
    if (_file == null) return;
    _saveTimer?.cancel();
    _saveTimer = Timer(const Duration(milliseconds: 300), saveNow);
  }

  Future<void> saveNow() async {
    final file = _file;
    if (file == null) return;
    _saveTimer?.cancel();
    try {
      final tmp = File('${file.path}.tmp');
      await tmp.writeAsString(jsonEncode(_dump()), flush: true);
      if (await file.exists()) {
        await file.copy('${file.path}.bak');
      }
      await tmp.rename(file.path);
    } catch (_) {}
  }

  void _changed({bool local = true}) {
    notifyListeners();
    scheduleSave();
    if (local) onLocalChange?.call();
  }

  void _touch(Item it) {
    it.u = nowMs();
    it.dirty = true;
  }

  // ---------- Задачи ----------

  /// Незавершённые: сначала закреплённые, потом остальные, в порядке пользователя.
  List<Task> get openTasks {
    final l = _tasks.values.where((t) => !t.deleted && !t.done).toList();
    l.sort((a, b) {
      if (a.pinned != b.pinned) return a.pinned ? -1 : 1;
      final c = a.order.compareTo(b.order);
      return c != 0 ? c : b.created.compareTo(a.created);
    });
    return l;
  }

  List<Task> get doneTasks {
    final l = _tasks.values.where((t) => !t.deleted && t.done).toList();
    l.sort((a, b) => b.u.compareTo(a.u));
    return l;
  }

  Task? task(String id) => _tasks[id];

  double _topOrder(bool pinned) {
    final same = _tasks.values.where((t) => !t.deleted && !t.done && t.pinned == pinned);
    if (same.isEmpty) return 0;
    return same.map((t) => t.order).reduce((a, b) => a < b ? a : b) - 1;
  }

  Task? addTask(String text) {
    final v = text.trim();
    if (v.isEmpty) return null;
    final now = nowMs();
    final t = Task(id: newId(), u: now, text: v, created: now, order: _topOrder(false), dirty: true);
    _tasks[t.id] = t;
    _changed();
    return t;
  }

  void setTaskDone(String id, bool done) {
    final t = _tasks[id];
    if (t == null) return;
    t.done = done;
    if (!done) t.order = _topOrder(t.pinned);
    _touch(t);
    _changed();
  }

  void setTaskPinned(String id, bool pinned) {
    final t = _tasks[id];
    if (t == null) return;
    t.pinned = pinned;
    t.order = _topOrder(pinned);
    _touch(t);
    _changed();
  }

  void editTask(String id, String text) {
    final t = _tasks[id];
    final v = text.trim();
    if (t == null || v.isEmpty) return;
    t.text = v;
    _touch(t);
    _changed();
  }

  void deleteTask(String id) {
    final t = _tasks[id];
    if (t == null) return;
    t.deleted = true;
    _touch(t);
    _changed();
  }

  void clearDone() {
    for (final t in _tasks.values.where((t) => !t.deleted && t.done)) {
      t.deleted = true;
      _touch(t);
    }
    _changed();
  }

  /// Перетаскивание: [oldIndex] и [newIndex] — позиции в [openTasks]
  /// (newIndex — место вставки после удаления элемента из списка).
  void reorderTask(int oldIndex, int newIndex) {
    final list = openTasks;
    if (oldIndex < 0 || oldIndex >= list.length) return;
    final t = list.removeAt(oldIndex);
    final pinnedCount = list.where((x) => x.pinned).length;
    var idx = newIndex.clamp(0, list.length);
    // Задача остаётся в своей группе (закреплённые / обычные)
    idx = t.pinned ? idx.clamp(0, pinnedCount) : idx.clamp(pinnedCount, list.length);
    final prev = idx > 0 && list[idx - 1].pinned == t.pinned ? list[idx - 1] : null;
    final next = idx < list.length && list[idx].pinned == t.pinned ? list[idx] : null;
    if (prev != null && next != null) {
      t.order = (prev.order + next.order) / 2;
    } else if (prev != null) {
      t.order = prev.order + 1;
    } else if (next != null) {
      t.order = next.order - 1;
    } else {
      t.order = 0;
    }
    _touch(t);
    _changed();
  }

  // ---------- Заметки ----------

  List<Note> get notes {
    final l = _notes.values.where((n) => !n.deleted).toList();
    l.sort((a, b) {
      if (a.pinned != b.pinned) return a.pinned ? -1 : 1;
      return b.u.compareTo(a.u);
    });
    return l;
  }

  Note? note(String id) => _notes[id];

  Note createNote() {
    final now = nowMs();
    final n = Note(id: newId(), u: now, created: now);
    _notes[n.id] = n; // пустая заметка не отправляется, пока в ней нет текста
    return n;
  }

  void updateNote(String id, {String? title, String? body, bool? pinned}) {
    final n = _notes[id];
    if (n == null) return;
    if (title != null) n.title = title;
    if (body != null) n.body = body;
    if (pinned != null) n.pinned = pinned;
    _touch(n);
    _changed();
  }

  void deleteNote(String id) {
    final n = _notes[id];
    if (n == null) return;
    if (!n.dirty && n.u == n.created && n.isEmpty) {
      _notes.remove(id); // так и не была сохранена
      _changed(local: false);
      return;
    }
    n.deleted = true;
    _touch(n);
    _changed();
  }

  // ---------- Настройки ----------

  void setRemindMinutes(int m) {
    settings.remindMinutes = ((m % 1440) + 1440) % 1440;
    _touch(settings);
    _changed();
  }

  void setTheme(ThemeChoice t) {
    theme = t;
    _changed(local: false);
  }

  void setStyle(AppStyle st) {
    style = st;
    _changed(local: false);
  }

  void setLastReminderDay(String d) {
    lastReminderDay = d;
    scheduleSave();
  }

  void setLinkApp(String site, String? package) {
    package == null ? linkApps.remove(site) : linkApps[site] = package;
    _changed(local: false);
  }

  void clearLinkApps() {
    linkApps.clear();
    _changed(local: false);
  }

  void setPermsAsked() {
    permsAsked = true;
    scheduleSave();
  }

  void setAutostartAsked() {
    autostartAsked = true;
    scheduleSave();
  }

  // ---------- Синхронизация ----------

  /// Новый код: всё локальное будет отправлено в новое хранилище.
  void setCode(String newCode) {
    code = newCode;
    cursor = null;
    moved = false;
    for (final it in allItems) {
      it.dirty = true;
    }
    if (settings.u == 0) {
      settings.u = 1; // чтобы время напоминания тоже синхронизировалось
      settings.dirty = true;
    }
    _changed();
  }

  void setMoved() {
    if (moved) return;
    moved = true;
    _changed(local: false);
  }

  void setCursor(String? c) {
    cursor = c;
    scheduleSave();
  }

  List<Item> get dirtyItems => allItems.where((i) => i.dirty && !(i is Note && i.isEmpty && !i.deleted)).toList();

  List<String> get allIds => allItems.map((i) => i.id).toList();

  void markClean(String id, int u) {
    final it = id == 'settings' ? settings : (_tasks[id] ?? _notes[id]);
    if (it != null && it.u == u) {
      it.dirty = false;
      scheduleSave();
    }
  }

  /// Правка с сервера. Побеждает более поздняя.
  bool applyRemote(Map<String, dynamic> json) {
    final remote = Item.fromJson(json);
    if (remote == null) return false;
    final Item? local = remote is SharedSettings ? (settings.u > 0 ? settings : null) : (_tasks[remote.id] ?? _notes[remote.id]);
    if (local != null && local.u >= remote.u) return false;
    _put(remote);
    return true;
  }

  void remoteApplied() => _changed(local: false);
}

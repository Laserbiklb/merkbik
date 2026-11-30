import 'dart:math';

final _rnd = Random.secure();

String newId() {
  const c = 'abcdefghijklmnopqrstuvwxyz0123456789';
  return List.generate(16, (_) => c[_rnd.nextInt(c.length)]).join();
}

String newSyncCode() {
  const c = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
  String g() => List.generate(4, (_) => c[_rnd.nextInt(c.length)]).join();
  return 'MERK-${g()}-${g()}-${g()}';
}

/// Приводит введённый код к виду MERK-XXXX-XXXX-XXXX; null, если формат не тот.
String? normalizeCode(String input) {
  var s = input.toUpperCase().replaceAll(RegExp(r'[^A-Z0-9]'), '');
  if (s.startsWith('MERK')) s = s.substring(4);
  if (s.length != 12) return null;
  return 'MERK-${s.substring(0, 4)}-${s.substring(4, 8)}-${s.substring(8, 12)}';
}

int nowMs() => DateTime.now().millisecondsSinceEpoch;

abstract class Item {
  Item({required this.id, required this.u, this.deleted = false, this.dirty = false});
  final String id;
  int u; // время последней правки, мс
  bool deleted;
  bool dirty; // ещё не отправлено на сервер

  String get type;
  Map<String, dynamic> payload();

  Map<String, dynamic> toJson() => {
        'id': id,
        'type': type,
        'u': u,
        if (deleted) 'deleted': true,
        ...payload(),
      };

  static Item? fromJson(Map<String, dynamic> j) {
    switch (j['type']) {
      case 'task':
        return Task.fromJson(j);
      case 'note':
        return Note.fromJson(j);
      case 'settings':
        return SharedSettings.fromJson(j);
    }
    return null;
  }
}

class Task extends Item {
  Task({
    required super.id,
    required super.u,
    super.deleted,
    super.dirty,
    required this.text,
    required this.created,
    this.done = false,
    this.pinned = false,
    this.order = 0,
  });

  String text;
  bool done;
  bool pinned;
  double order;
  int created;

  @override
  String get type => 'task';

  int get ageDays => max(0, (nowMs() - created) ~/ Duration.millisecondsPerDay);

  @override
  Map<String, dynamic> payload() =>
      {'text': text, 'done': done, 'pinned': pinned, 'order': order, 'created': created};

  factory Task.fromJson(Map<String, dynamic> j) => Task(
        id: j['id'] as String,
        u: (j['u'] as num?)?.toInt() ?? 0,
        deleted: j['deleted'] == true,
        text: (j['text'] ?? '') as String,
        done: j['done'] == true,
        pinned: j['pinned'] == true,
        order: (j['order'] as num?)?.toDouble() ?? 0,
        created: (j['created'] as num?)?.toInt() ?? 0,
      );
}

class Note extends Item {
  Note({
    required super.id,
    required super.u,
    super.deleted,
    super.dirty,
    this.title = '',
    this.body = '',
    this.pinned = false,
    required this.created,
  });

  String title;
  String body;
  bool pinned;
  int created;

  @override
  String get type => 'note';

  bool get isEmpty => title.trim().isEmpty && body.trim().isEmpty;

  @override
  Map<String, dynamic> payload() =>
      {'title': title, 'body': body, 'pinned': pinned, 'created': created};

  factory Note.fromJson(Map<String, dynamic> j) => Note(
        id: j['id'] as String,
        u: (j['u'] as num?)?.toInt() ?? 0,
        deleted: j['deleted'] == true,
        title: (j['title'] ?? '') as String,
        body: (j['body'] ?? '') as String,
        pinned: j['pinned'] == true,
        created: (j['created'] as num?)?.toInt() ?? 0,
      );
}

/// Настройки, общие для всех устройств (время напоминания).
class SharedSettings extends Item {
  SharedSettings({super.id = 'settings', required super.u, super.dirty, this.remindMinutes = 20 * 60});

  int remindMinutes; // минуты от полуночи

  @override
  String get type => 'settings';

  @override
  Map<String, dynamic> payload() => {'remind': remindMinutes};

  factory SharedSettings.fromJson(Map<String, dynamic> j) => SharedSettings(
        u: (j['u'] as num?)?.toInt() ?? 0,
        remindMinutes: ((j['remind'] as num?)?.toInt() ?? 20 * 60).clamp(0, 1439),
      );
}

import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:merkbik/app.dart';
import 'package:merkbik/links.dart';
import 'package:merkbik/markup.dart';
import 'package:merkbik/models.dart';
import 'package:merkbik/reminder.dart';
import 'package:merkbik/store.dart';
import 'package:merkbik/sync.dart';
import 'package:merkbik/theme.dart';
import 'package:merkbik/ui/home.dart';
import 'package:merkbik/updater.dart';

/// Простейшая имитация Firestore: хранит документы и отвечает на commit / runQuery.
class FakeFirestore {
  final Map<String, Map<String, dynamic>> docs = {}; // полное имя -> {fields, s}
  int clock = 0;
  bool down = false;

  MockClient get client => MockClient((req) async {
        if (down) throw Exception('offline');
        final body = jsonDecode(req.body) as Map<String, dynamic>;
        if (req.url.path.endsWith(':commit')) {
          for (final w in body['writes'] as List) {
            if (w['delete'] != null) {
              docs.remove(w['delete']);
            } else {
              clock++;
              final s = DateTime.utc(2026, 1, 1).add(Duration(seconds: clock * 60)).toIso8601String();
              final fields = Map<String, dynamic>.from(w['update']['fields'] as Map);
              fields['s'] = {'timestampValue': s};
              docs[w['update']['name'] as String] = fields;
            }
          }
          return http.Response('{}', 200);
        }
        final vault = req.url.path.split('/merkbik/').last.replaceAll(':runQuery', '');
        final after = body['structuredQuery']['where']?['fieldFilter']?['value']?['timestampValue'] as String?;
        final rows = <Map<String, dynamic>>[];
        docs.forEach((name, fields) {
          if (!name.contains('/merkbik/$vault/items/')) return;
          final s = DateTime.parse(fields['s']['timestampValue'] as String);
          if (after != null && !s.isAfter(DateTime.parse(after))) return;
          rows.add({
            'document': {'name': name, 'fields': fields}
          });
        });
        return http.Response.bytes(utf8.encode(jsonEncode(rows.isEmpty ? [{'readTime': 'x'}] : rows)), 200);
      });
}

void main() {
  test('коды и версии', () {
    final c = newSyncCode();
    expect(RegExp(r'^MERK-[A-Z2-9]{4}-[A-Z2-9]{4}-[A-Z2-9]{4}$').hasMatch(c), true);
    expect(normalizeCode(' merk 7f3k-92qx abcd '), 'MERK-7F3K-92QX-ABCD');
    expect(normalizeCode('7F3K92QXABCD'), 'MERK-7F3K-92QX-ABCD');
    expect(normalizeCode('MERK-123'), null);
    expect(linkSite(parseLink('www.youtube.com/watch?v=abc).')!), 'youtube.com');
    expect(parseLink('https://m.youtube.com/x,').toString(), 'https://m.youtube.com/x');
    expect(Updater.isNewer('v1.0.12', '1.0.9'), true);
    expect(Updater.isNewer('v1.0.9', '1.0.9'), false);
    expect(Updater.isNewer('v1.0.2', '1.1.0'), false);
  });

  test('задачи: порядок, закрепление, перетаскивание', () {
    final s = Store(null);
    for (final t in ['a', 'b', 'c', 'd']) {
      s.addTask(t);
    }
    expect(s.openTasks.map((t) => t.text), ['d', 'c', 'b', 'a']); // новые сверху
    s.setTaskPinned(s.openTasks[3].id, true);
    expect(s.openTasks.map((t) => t.text), ['a', 'd', 'c', 'b']);
    s.reorderTask(1, 3); // d в конец
    expect(s.openTasks.map((t) => t.text), ['a', 'c', 'b', 'd']);
    s.reorderTask(3, 0); // d наверх, но не выше закреплённой
    expect(s.openTasks.map((t) => t.text), ['a', 'd', 'c', 'b']);
    s.reorderTask(0, 3); // закреплённая остаётся в своей группе
    expect(s.openTasks.first.text, 'a');
    s.setTaskDone(s.openTasks[1].id, true);
    expect(s.openTasks.length, 3);
    expect(s.doneTasks.single.text, 'd');
    expect(reminderText(s)!.title, 'У тебя 3 задачи');
    expect(reminderText(s)!.body, 'a, c, b');
    s.clearDone();
    expect(s.doneTasks, isEmpty);
  });

  test('разметка заметок', () {
    const body = '# План\n☐ мука\n☑ яйца\n**важно** см. https://example.com';
    expect(plainText(body), 'План\n☐ мука\n☑ яйца\nважно см. https://example.com');
    expect(checkStats(body), (1, 2));
    expect(toggleCheck(body, 1).split('\n')[1], '☑ мука');
    expect(toggleCheck(body, 2).split('\n')[2], '☐ яйца');

    final c = MarkupController(text: '☐ мука');
    final before = c.value;
    c.value = const TextEditingValue(text: '☐ мука\n', selection: TextSelection.collapsed(offset: 7));
    c.handleNewline(before);
    expect(c.text, '☐ мука\n☐ ');
    final b2 = c.value;
    c.value = const TextEditingValue(text: '☐ мука\n☐ \n', selection: TextSelection.collapsed(offset: 10));
    c.handleNewline(b2);
    expect(c.text, '☐ мука\n'); // Enter на пустом пункте заканчивает список

    final d = MarkupController(text: 'привет мир');
    d.selection = const TextSelection(baseOffset: 7, extentOffset: 10);
    d.toggleBold();
    expect(d.text, 'привет **мир**');
    d.toggleBold();
    expect(d.text, 'привет мир');
    d.toggleHeading();
    expect(d.text, '# привет мир');
    d.toggleCheckbox();
    expect(d.text, '☐ привет мир');
  });

  test('синхронизация двух устройств, офлайн и смена кода', () async {
    final fs = FakeFirestore();
    final a = Store(null), b = Store(null);
    final sa = SyncService(a, client: fs.client), sb = SyncService(b, client: fs.client);
    final code = newSyncCode();
    a.setCode(code);
    a.addTask('молоко');
    a.updateNote(a.createNote().id, title: 'Покупки', body: '☐ хлеб');
    await sa.syncNow();
    expect(sa.state, SyncState.idle);
    expect(a.dirtyItems, isEmpty);

    b.setCode(code);
    await sb.syncNow();
    expect(b.openTasks.single.text, 'молоко');
    expect(b.notes.single.title, 'Покупки');

    // офлайн-правка на b, потом сеть возвращается
    fs.down = true;
    b.setTaskDone(b.openTasks.single.id, true);
    b.addTask('сыр');
    await sb.syncNow();
    expect(sb.state, SyncState.offline);
    expect(b.dirtyItems.length, 2);
    fs.down = false;
    await sb.syncNow();
    await sa.syncNow();
    expect(a.openTasks.single.text, 'сыр');
    expect(a.doneTasks.single.text, 'молоко');

    // удаление доходит до второго устройства
    a.deleteTask(a.openTasks.single.id);
    b.setRemindMinutes(9 * 60);
    await sa.syncNow();
    await sb.syncNow();
    await sa.syncNow();
    expect(b.openTasks, isEmpty);
    expect(a.settings.remindMinutes, 540);

    // смена кода: старое хранилище пустеет, b узнаёт, что код сменили
    expect(await sa.changeCode(), null);
    expect(a.code, isNot(code));
    final oldVault = SyncService.vaultOf(code);
    expect(fs.docs.keys.where((k) => k.contains(oldVault)).map((k) => k.split('/').last), ['_moved']);
    await sb.syncNow();
    expect(sb.state, SyncState.moved);
    sb.useCode(a.code!);
    for (var i = 0; i < 50 && sb.state != SyncState.idle; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 10));
    }
    expect(sb.state, SyncState.idle);
    expect(b.notes.single.title, 'Покупки');
  });

  testWidgets('главный экран: добавить и выполнить задачу', (tester) async {
    final store = Store(null)..code = 'MERK-AAAA-BBBB-CCCC';
    final sync = SyncService(store, client: MockClient((_) async => http.Response('[]', 200)));
    app = App(store, sync, Reminder(store));
    await tester.pumpWidget(MaterialApp(theme: Palette.night.theme(), home: const Home()));
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('Задачи · 0'), findsOneWidget);
    await tester.enterText(find.byType(TextField).last, 'Пирожки с капустой');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('Пирожки с капустой'), findsOneWidget);
    expect(find.text('Задачи · 1'), findsOneWidget);
    await tester.tap(find.byTooltip('Отметить выполненной'));
    for (var i = 0; i < 12; i++) {
      await tester.pump(const Duration(milliseconds: 150));
    }
    expect(find.text('ГОТОВО · 1'), findsOneWidget);
    expect(find.text('Всё сделано'), findsOneWidget);
    await tester.tap(find.text('Заметки · 0'));
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.textContaining('Заметок пока нет'), findsOneWidget);
  });
}

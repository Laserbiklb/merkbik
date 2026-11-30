import 'package:material_ui/material_ui.dart';

import 'dart:math' as math;

import '../anim.dart';
import '../app.dart';
import '../models.dart';
import '../theme.dart';
import 'widgets.dart';

/// Вкладка «Задачи»: список, свайпы, перетаскивание, быстрый ввод.
class TasksView extends StatefulWidget {
  const TasksView({super.key, required this.query, required this.quickFocus});
  final String query;
  final FocusNode quickFocus;

  @override
  State<TasksView> createState() => _TasksViewState();
}

class _TasksViewState extends State<TasksView> {
  final _quick = TextEditingController();
  bool _doneOpen = true;

  @override
  void dispose() {
    _quick.dispose();
    super.dispose();
  }

  void _add() {
    final t = app.store.addTask(_quick.text);
    if (t != null) flashIds.add(t.id);
    _quick.clear();
    widget.quickFocus.requestFocus();
  }

  bool _hit(Task t) => widget.query.isEmpty || t.text.toLowerCase().contains(widget.query);

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final store = app.store;
    final searching = widget.query.isNotEmpty;
    final open = store.openTasks.where(_hit).toList();
    final done = store.doneTasks.where(_hit).toList();

    Widget list;
    if (open.isEmpty && done.isEmpty) {
      list = Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Text(
            searching ? 'Ничего не найдено' : 'Задач пока нет.\nНапиши первую внизу.',
            textAlign: TextAlign.center,
            style: TextStyle(color: p.muted, fontSize: 16, height: 1.5),
          ),
        ),
      );
    } else {
      list = CustomScrollView(
        slivers: [
          if (open.isEmpty && !searching)
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 28, 20, 20),
                child: Pulsing(
                  child: Text(
                    'Всё сделано',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontFamily: display, fontWeight: FontWeight.w500, fontSize: 22, color: p.accent, shadows: p.textGlow(p.accent)),
                  ),
                ),
              ),
            ),
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 0),
            sliver: searching
                ? SliverList.builder(itemCount: open.length, itemBuilder: (_, i) => TaskTile(key: ValueKey(open[i].id), task: open[i], index: i, draggable: false))
                : SliverReorderableList(
                    itemCount: open.length,
                    itemBuilder: (_, i) => TaskTile(key: ValueKey(open[i].id), task: open[i], index: i, draggable: true),
                    onReorderItem: store.reorderTask,
                    proxyDecorator: (child, _, _) => Material(
                      color: Colors.transparent,
                      child: DecoratedBox(
                        decoration: BoxDecoration(borderRadius: BorderRadius.circular(14), boxShadow: p.glow(p.accent)),
                        child: child,
                      ),
                    ),
                  ),
          ),
          if (done.isNotEmpty)
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
              sliver: SliverToBoxAdapter(
                child: Row(children: [
                  Expanded(
                    child: InkWell(
                      borderRadius: BorderRadius.circular(10),
                      onTap: () => setState(() => _doneOpen = !_doneOpen),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        child: Row(children: [
                          Text('ГОТОВО · ${done.length}', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, letterSpacing: 0.6, color: p.muted)),
                          Icon(_doneOpen ? Icons.expand_less : Icons.expand_more, size: 20, color: p.muted),
                        ]),
                      ),
                    ),
                  ),
                  if (_doneOpen && !searching)
                    TextButton(
                      onPressed: () async {
                        if (await confirm(context, title: 'Удалить все выполненные?', text: 'Задач: ${done.length}')) store.clearDone();
                      },
                      child: Text('Очистить', style: TextStyle(color: p.muted)),
                    ),
                ]),
              ),
            ),
          if (done.isNotEmpty && _doneOpen)
            SliverPadding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              sliver: SliverList.builder(itemCount: done.length, itemBuilder: (_, i) => TaskTile(key: ValueKey(done[i].id), task: done[i], index: i, draggable: false)),
            ),
          const SliverToBoxAdapter(child: SizedBox(height: 16)),
        ],
      );
    }

    return Column(children: [
      Expanded(child: list),
      Container(
        decoration: BoxDecoration(color: p.bg, border: Border(top: BorderSide(color: p.border))),
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
        child: Row(children: [
          Expanded(
            child: TextField(
              controller: _quick,
              focusNode: widget.quickFocus,
              textCapitalization: TextCapitalization.sentences,
              textInputAction: TextInputAction.done,
              onSubmitted: (_) => _add(),
              style: const TextStyle(fontSize: 16),
              decoration: fieldDecoration(p, 'Быстрая задача…'),
            ),
          ),
          const SizedBox(width: 10),
          Tooltip(
            message: 'Добавить задачу',
            child: PressPulse(color: p.accent, child: Container(
              decoration: BoxDecoration(borderRadius: BorderRadius.circular(16), boxShadow: p.glow(p.accent)),
              child: Material(
                color: p.accent,
                borderRadius: BorderRadius.circular(16),
                clipBehavior: Clip.antiAlias,
                child: InkWell(onTap: _add, child: SizedBox(width: 52, height: 52, child: Icon(Icons.add_rounded, color: p.onAccent, size: 28))),
              ),
            )),
          ),
        ]),
      ),
    ]);
  }
}

/// Одна задача в списке: свайпы, меню, анимации выполнения, появления и удаления.
class TaskTile extends StatefulWidget {
  const TaskTile({super.key, required this.task, required this.index, required this.draggable});
  final Task task;
  final int index;
  final bool draggable;

  @override
  State<TaskTile> createState() => _TaskTileState();
}

class _TaskTileState extends State<TaskTile> with TickerProviderStateMixin {
  late final _size = AnimationController(vsync: this, duration: const Duration(milliseconds: 240), value: 1);
  late final _check = AnimationController(vsync: this, duration: const Duration(milliseconds: 420));
  bool _busy = false;

  Task get t => widget.task;

  @override
  void initState() {
    super.initState();
    if (flashIds.remove(t.id)) _size.forward(from: 0);
  }

  @override
  void didUpdateWidget(TaskTile old) {
    super.didUpdateWidget(old);
    if (flashIds.remove(t.id)) {
      _busy = false;
      _check.value = 0;
      _size.forward(from: 0);
    } else if (!_busy && _size.value == 0) {
      _size.value = 1;
    }
  }

  @override
  void dispose() {
    _size.dispose();
    _check.dispose();
    super.dispose();
  }

  /// Свернуть строку, затем выполнить действие; [reappear] — элемент появится в другом месте.
  Future<void> _leave(VoidCallback action, {bool reappear = false}) async {
    await _size.reverse();
    if (reappear) flashIds.add(t.id);
    action();
  }

  Future<void> _complete() async {
    if (_busy) return;
    _busy = true;
    await _check.forward();
    await _leave(() => app.store.setTaskDone(t.id, true), reappear: true);
  }

  Future<void> _reopen() async {
    if (_busy) return;
    _busy = true;
    await _leave(() => app.store.setTaskDone(t.id, false), reappear: true);
  }

  Future<void> _askDelete() async {
    if (_busy) return;
    if (!await confirm(context, title: 'Удалить «${t.text}»?')) return;
    if (!mounted) return;
    _busy = true;
    await _leave(() => app.store.deleteTask(t.id));
  }

  Future<void> _togglePin() async {
    if (_busy) return;
    _busy = true;
    final pin = !t.pinned;
    await _leave(() => app.store.setTaskPinned(t.id, pin), reappear: true);
  }

  void _menu() {
    final p = Palette.of(context);
    showModalBottomSheet<void>(
      context: context,
      builder: (ctx) {
        Widget row(IconData icon, String label, Color color, VoidCallback onTap) => ListTile(
              leading: Icon(icon, color: color),
              title: Text(label, style: TextStyle(color: color, fontWeight: FontWeight.w600)),
              onTap: () {
                Navigator.pop(ctx);
                onTap();
              },
            );
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(8, 16, 8, 12),
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                child: Text(t.text, maxLines: 3, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600)),
              ),
              row(Icons.edit_outlined, 'Изменить', p.text, () async {
                final v = await promptText(context, title: 'Изменить задачу', initial: t.text);
                if (v != null) app.store.editTask(t.id, v);
              }),
              row(Icons.push_pin_outlined, t.pinned ? 'Открепить' : 'Закрепить вверху', p.accent2, _togglePin),
              row(Icons.delete_outline, 'Удалить', p.danger, _askDelete),
            ]),
          ),
        );
      },
    );
  }

  Widget _swipeBg(Palette p, {required bool done}) => Container(
        decoration: BoxDecoration(color: done ? p.accent : p.danger, borderRadius: BorderRadius.circular(14)),
        padding: const EdgeInsets.symmetric(horizontal: 18),
        alignment: done ? Alignment.centerLeft : Alignment.centerRight,
        child: Text(done ? 'Выполнено' : 'Удалить',
            style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14, color: done ? p.onAccent : Colors.white)),
      );

  /// Квадратик-галочка. [k] — ход анимации выполнения (0…1).
  Widget _box(Palette p, Color color, double k, {required bool aged}) {
    final burst = math.sin(math.pi * k);
    return SizedBox(
      width: 48,
      height: 48,
      child: Center(
        child: Transform.scale(
          scale: 1 + 0.25 * burst,
          child: Container(
            width: 22,
            height: 22,
            decoration: BoxDecoration(
              color: Color.lerp(Colors.transparent, color, Curves.easeOut.transform(k)),
              borderRadius: BorderRadius.circular(7),
              border: Border.all(color: color, width: 2),
              boxShadow: Palette.flat || !p.dark
                  ? null
                  : [
                      if (aged || burst > 0) BoxShadow(color: color.withValues(alpha: aged ? 0.6 : 0.8 * burst), blurRadius: 9 + 14 * burst),
                    ],
            ),
            child: CustomPaint(painter: CheckPainter(k, p.onAccent)),
          ),
        ),
      ),
    );
  }

  Widget _openRow(Palette p) {
    final age = t.ageDays;
    final ageColor = age >= 8 ? p.danger : (age >= 4 ? p.warn : p.accent);
    return AnimatedBuilder(
      animation: _check,
      builder: (context, _) {
        final k = _check.value;
        return Container(
          decoration: BoxDecoration(
            color: p.surface,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: t.pinned ? p.accent2 : p.border),
            boxShadow: t.pinned ? p.glow(p.accent2, strength: 0.6) : null,
          ),
          child: Row(children: [
            Tooltip(
              message: 'Отметить выполненной',
              child: PressPulse(
                color: ageColor,
                radius: 24,
                child: InkResponse(onTap: _complete, radius: 24, child: _box(p, k > 0 ? p.accent : ageColor, k, aged: age >= 4)),
              ),
            ),
            Expanded(
              child: InkWell(
                borderRadius: BorderRadius.circular(10),
                onTap: _menu,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 52),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    child: Row(children: [
                      if (t.pinned) ...[Icon(Icons.push_pin, size: 16, color: p.accent2), const SizedBox(width: 6)],
                      Expanded(
                        child: Text(
                          t.text,
                          style: TextStyle(
                            fontSize: 16,
                            height: 1.35,
                            color: Color.lerp(p.text, p.muted, k),
                            decoration: k > 0.45 ? TextDecoration.lineThrough : null,
                            decorationColor: p.muted,
                          ),
                        ),
                      ),
                      if (age >= 4)
                        Container(
                          margin: const EdgeInsets.only(left: 8),
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                          decoration: BoxDecoration(borderRadius: BorderRadius.circular(8), border: Border.all(color: ageColor)),
                          child: Text('$age дн.', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: ageColor)),
                        ),
                    ]),
                  ),
                ),
              ),
            ),
            if (widget.draggable)
              ReorderableDragStartListener(
                index: widget.index,
                child: MouseRegion(
                  cursor: SystemMouseCursors.grab,
                  child: SizedBox(width: 40, height: 52, child: Icon(Icons.drag_indicator, color: p.muted, size: 22, semanticLabel: 'Перетащить')),
                ),
              )
            else
              const SizedBox(width: 12),
          ]),
        );
      },
    );
  }

  Widget _doneRow(Palette p) => Opacity(
        opacity: 0.6,
        child: Row(children: [
          Tooltip(
            message: 'Вернуть в незавершённые',
            child: PressPulse(
              color: p.accent,
              radius: 24,
              child: InkResponse(onTap: _reopen, radius: 24, child: _box(p, p.accent, 1, aged: false)),
            ),
          ),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Text(t.text, style: TextStyle(fontSize: 16, color: p.muted, decoration: TextDecoration.lineThrough, decorationColor: p.muted)),
            ),
          ),
          const SizedBox(width: 12),
        ]),
      );

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return Collapsible(
      animation: _size,
      child: Padding(
        padding: EdgeInsets.only(bottom: t.done ? 0 : 8),
        child: Dismissible(
          key: ValueKey('swipe-${t.id}'),
          direction: t.done ? DismissDirection.endToStart : DismissDirection.horizontal,
          background: _swipeBg(p, done: !t.done),
          secondaryBackground: t.done ? null : _swipeBg(p, done: false),
          confirmDismiss: (dir) async {
            if (dir == DismissDirection.startToEnd) {
              _complete();
            } else {
              _askDelete();
            }
            return false;
          },
          child: t.done ? _doneRow(p) : _openRow(p),
        ),
      ),
    );
  }
}

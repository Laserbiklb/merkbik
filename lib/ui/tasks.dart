import 'package:material_ui/material_ui.dart';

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
    app.store.addTask(_quick.text);
    _quick.clear();
    widget.quickFocus.requestFocus();
  }

  bool _hit(Task t) => widget.query.isEmpty || t.text.toLowerCase().contains(widget.query);

  Future<void> _askDelete(Task t) async {
    if (await confirm(context, title: 'Удалить «${t.text}»?')) app.store.deleteTask(t.id);
  }

  void _menu(Task t) {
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
              row(Icons.push_pin_outlined, t.pinned ? 'Открепить' : 'Закрепить вверху', p.accent2, () => app.store.setTaskPinned(t.id, !t.pinned)),
              row(Icons.delete_outline, 'Удалить', p.danger, () => _askDelete(t)),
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

  Widget _openTile(Task t, int index, {required bool draggable}) {
    final p = Palette.of(context);
    final age = t.ageDays;
    final ageColor = age >= 8 ? p.danger : (age >= 4 ? p.warn : p.accent);
    return Padding(
      key: ValueKey(t.id),
      padding: const EdgeInsets.only(bottom: 8),
      child: Dismissible(
        key: ValueKey('swipe-${t.id}'),
        background: _swipeBg(p, done: true),
        secondaryBackground: _swipeBg(p, done: false),
        confirmDismiss: (dir) async {
          if (dir == DismissDirection.startToEnd) {
            app.store.setTaskDone(t.id, true);
          } else {
            await _askDelete(t);
          }
          return false;
        },
        child: Container(
          decoration: BoxDecoration(
            color: p.surface,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: t.pinned ? p.accent2 : p.border),
            boxShadow: t.pinned ? p.glow(p.accent2, strength: 0.6) : null,
          ),
          child: Row(children: [
            _CheckButton(color: ageColor, glow: age >= 4, checked: false, onTap: () => app.store.setTaskDone(t.id, true), label: 'Отметить выполненной'),
            Expanded(
              child: InkWell(
                borderRadius: BorderRadius.circular(10),
                onTap: () => _menu(t),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 52),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    child: Row(children: [
                      if (t.pinned) ...[Icon(Icons.push_pin, size: 16, color: p.accent2), const SizedBox(width: 6)],
                      Expanded(child: Text(t.text, style: const TextStyle(fontSize: 16, height: 1.35))),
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
            if (draggable)
              ReorderableDragStartListener(
                index: index,
                child: MouseRegion(
                  cursor: SystemMouseCursors.grab,
                  child: SizedBox(width: 40, height: 52, child: Icon(Icons.drag_indicator, color: p.muted, size: 22, semanticLabel: 'Перетащить')),
                ),
              )
            else
              const SizedBox(width: 12),
          ]),
        ),
      ),
    );
  }

  Widget _doneTile(Task t) {
    final p = Palette.of(context);
    return Dismissible(
      key: ValueKey('done-${t.id}'),
      direction: DismissDirection.endToStart,
      background: _swipeBg(p, done: false),
      confirmDismiss: (_) async {
        await _askDelete(t);
        return false;
      },
      child: Opacity(
        opacity: 0.6,
        child: Row(children: [
          _CheckButton(color: p.accent, glow: false, checked: true, onTap: () => app.store.setTaskDone(t.id, false), label: 'Вернуть в незавершённые'),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Text(t.text, style: TextStyle(fontSize: 16, color: p.muted, decoration: TextDecoration.lineThrough, decorationColor: p.muted)),
            ),
          ),
          const SizedBox(width: 12),
        ]),
      ),
    );
  }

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
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 0),
            sliver: searching
                ? SliverList.builder(itemCount: open.length, itemBuilder: (_, i) => _openTile(open[i], i, draggable: false))
                : SliverReorderableList(
                    itemCount: open.length,
                    itemBuilder: (_, i) => _openTile(open[i], i, draggable: true),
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
              sliver: SliverList.builder(itemCount: done.length, itemBuilder: (_, i) => _doneTile(done[i])),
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
            child: Container(
              decoration: BoxDecoration(borderRadius: BorderRadius.circular(16), boxShadow: p.glow(p.accent)),
              child: Material(
                color: p.accent,
                borderRadius: BorderRadius.circular(16),
                clipBehavior: Clip.antiAlias,
                child: InkWell(onTap: _add, child: SizedBox(width: 52, height: 52, child: Icon(Icons.add_rounded, color: p.onAccent, size: 28))),
              ),
            ),
          ),
        ]),
      ),
    ]);
  }
}

class _CheckButton extends StatelessWidget {
  const _CheckButton({required this.color, required this.glow, required this.checked, required this.onTap, required this.label});
  final Color color;
  final bool glow;
  final bool checked;
  final VoidCallback onTap;
  final String label;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return Tooltip(
      message: label,
      child: InkResponse(
        onTap: onTap,
        radius: 24,
        child: SizedBox(
          width: 48,
          height: 48,
          child: Center(
            child: Container(
              width: 22,
              height: 22,
              decoration: BoxDecoration(
                color: checked ? color : Colors.transparent,
                borderRadius: BorderRadius.circular(7),
                border: Border.all(color: color, width: 2),
                boxShadow: glow && p.dark ? [BoxShadow(color: color.withValues(alpha: 0.6), blurRadius: 9)] : null,
              ),
              child: checked ? Icon(Icons.check_rounded, size: 16, color: p.onAccent) : null,
            ),
          ),
        ),
      ),
    );
  }
}

import 'package:material_ui/material_ui.dart';

import '../anim.dart';
import '../app.dart';
import '../markup.dart';
import '../models.dart';
import '../theme.dart';
import 'note_page.dart';
import 'widgets.dart';

void openNote(BuildContext context, String id, {bool edit = false}) {
  Navigator.of(context).push(expandRoute<void>(context, (_) => NotePage(noteId: id, startEditing: edit)));
}

/// Вкладка «Заметки»: карточки в несколько колонок.
class NotesView extends StatelessWidget {
  const NotesView({super.key, required this.query});
  final String query;

  bool _hit(Note n) => query.isEmpty || '${n.title}\n${plainText(n.body)}'.toLowerCase().contains(query);

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final notes = app.store.notes.where((n) => !n.isEmpty).where(_hit).toList();
    return Stack(children: [
      if (notes.isEmpty)
        Center(
          child: Padding(
            padding: const EdgeInsets.all(32),
            child: Text(query.isEmpty ? 'Заметок пока нет.\nНажми «+», чтобы создать.' : 'Ничего не найдено',
                textAlign: TextAlign.center, style: TextStyle(color: p.muted, fontSize: 16, height: 1.5)),
          ),
        )
      else
        LayoutBuilder(builder: (context, c) {
          final cols = (c.maxWidth / 260).floor().clamp(2, 5);
          final columns = List.generate(cols, (_) => <Widget>[]);
          for (var i = 0; i < notes.length; i++) {
            columns[i % cols].add(NoteCard(key: ValueKey('${notes[i].id}-${notes[i].pinned}'), note: notes[i]));
          }
          return SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 110),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              for (var i = 0; i < cols; i++) ...[
                if (i > 0) const SizedBox(width: 10),
                Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: columns[i])),
              ],
            ]),
          );
        }),
      Positioned(
        right: 20,
        bottom: 24,
        child: Tooltip(
          message: 'Новая заметка',
          child: PressPulse(color: p.accent2, radius: 20, child: Builder(builder: (context) => Container(
            decoration: BoxDecoration(borderRadius: BorderRadius.circular(20), boxShadow: p.glow(p.accent2)),
            child: Material(
              color: p.accent2,
              borderRadius: BorderRadius.circular(20),
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                onTap: () => openNote(context, app.store.createNote().id, edit: true),
                child: SizedBox(width: 60, height: 60, child: Icon(Icons.add_rounded, color: p.onAccent, size: 30)),
              ),
            ),
          ))),
        ),
      ),
    ]);
  }
}

/// Карточка заметки с анимацией появления, закрепления и удаления.
class NoteCard extends StatefulWidget {
  const NoteCard({super.key, required this.note});
  final Note note;

  @override
  State<NoteCard> createState() => _NoteCardState();
}

class _NoteCardState extends State<NoteCard> with SingleTickerProviderStateMixin {
  late final _size = AnimationController(vsync: this, duration: const Duration(milliseconds: 260), value: 1);

  Note get n => widget.note;

  @override
  void initState() {
    super.initState();
    if (flashIds.remove(n.id)) _size.forward(from: 0);
  }

  @override
  void dispose() {
    _size.dispose();
    super.dispose();
  }

  Future<void> _delete() async {
    final name = n.title.trim().isEmpty ? 'заметку' : '«${n.title.trim()}»';
    if (!await confirm(context, title: 'Удалить $name?')) return;
    if (!mounted) return;
    await _size.reverse();
    app.store.deleteNote(n.id);
  }

  Future<void> _togglePin() async {
    final pin = !n.pinned;
    await _size.reverse();
    flashIds.add(n.id);
    app.store.updateNote(n.id, pinned: pin);
  }

  void _menu() {
    final p = Palette.of(context);
    showModalBottomSheet<void>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(8, 16, 8, 12),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            ListTile(
              leading: Icon(Icons.push_pin_outlined, color: p.accent2),
              title: Text(n.pinned ? 'Открепить' : 'Закрепить вверху', style: TextStyle(color: p.accent2, fontWeight: FontWeight.w600)),
              onTap: () {
                Navigator.pop(ctx);
                _togglePin();
              },
            ),
            ListTile(
              leading: Icon(Icons.delete_outline, color: p.danger),
              title: Text('Удалить', style: TextStyle(color: p.danger, fontWeight: FontWeight.w600)),
              onTap: () {
                Navigator.pop(ctx);
                _delete();
              },
            ),
          ]),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final preview = plainText(n.body).split('\n').where((l) => l.trim().isNotEmpty).take(6).join('\n');
    final hasTitle = n.title.trim().isNotEmpty || n.pinned;
    return Collapsible(
      animation: _size,
      child: ScaleTransition(
        scale: Tween(begin: 0.85, end: 1.0).animate(CurvedAnimation(parent: _size, curve: Curves.easeOutBack)),
        child: Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: Container(
            decoration: BoxDecoration(borderRadius: BorderRadius.circular(16), boxShadow: n.pinned ? p.glow(p.accent2, strength: 0.6) : null),
            child: Material(
              color: p.surface,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16), side: BorderSide(color: n.pinned ? p.accent2 : p.border)),
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                onTap: () => openNote(context, n.id),
                onLongPress: _menu,
                onSecondaryTap: _menu,
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    if (hasTitle)
                      Row(children: [
                        if (n.pinned) ...[Icon(Icons.push_pin, size: 14, color: p.accent2), const SizedBox(width: 6)],
                        Expanded(
                          child: Text(n.title.trim().isEmpty ? 'Без названия' : n.title.trim(),
                              maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
                        ),
                      ]),
                    if (preview.isNotEmpty) ...[
                      if (hasTitle) const SizedBox(height: 8),
                      Text(preview, maxLines: 8, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 13, height: 1.45, color: p.muted)),
                    ],
                  ]),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

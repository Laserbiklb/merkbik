import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../app.dart';
import '../markup.dart';
import '../theme.dart';
import 'widgets.dart';

/// Одна заметка: просмотр (ссылки и галочки работают) и редактирование.
class NotePage extends StatefulWidget {
  const NotePage({super.key, required this.noteId, this.startEditing = false});
  final String noteId;
  final bool startEditing;

  @override
  State<NotePage> createState() => _NotePageState();
}

class _NotePageState extends State<NotePage> {
  late final TextEditingController _title;
  late final MarkupController _body;
  final _bodyFocus = FocusNode();
  final _titleFocus = FocusNode();
  late bool _editing = widget.startEditing;
  late TextEditingValue _prev;
  Timer? _debounce;
  bool _deleted = false;

  @override
  void initState() {
    super.initState();
    final n = app.store.note(widget.noteId);
    _title = TextEditingController(text: n?.title ?? '');
    _body = MarkupController(text: n?.body ?? '');
    _prev = _body.value;
    app.store.addListener(_onStore);
    if (widget.startEditing) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _titleFocus.requestFocus());
    }
  }

  @override
  void dispose() {
    app.store.removeListener(_onStore);
    _debounce?.cancel();
    _flush();
    final n = app.store.note(widget.noteId);
    if (!_deleted && n != null && !n.deleted && n.isEmpty) {
      scheduleMicrotask(() => app.store.deleteNote(widget.noteId));
    }
    _title.dispose();
    _body.dispose();
    _bodyFocus.dispose();
    _titleFocus.dispose();
    super.dispose();
  }

  /// Правка пришла с другого устройства, пока заметка открыта для чтения.
  void _onStore() {
    if (!mounted) return;
    final n = app.store.note(widget.noteId);
    if (n == null || n.deleted) {
      if (!_deleted) {
        _deleted = true;
        Navigator.of(context).maybePop();
      }
      return;
    }
    if (!_editing && _debounce?.isActive != true) {
      if (_body.text != n.body) _body.text = n.body;
      if (!_titleFocus.hasFocus && _title.text != n.title) _title.text = n.title;
    }
    setState(() {});
  }

  void _flush() {
    final n = app.store.note(widget.noteId);
    if (n == null || _deleted) return;
    if (n.title != _title.text || n.body != _body.text) {
      app.store.updateNote(widget.noteId, title: _title.text, body: _body.text);
    }
  }

  void _changed() {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 400), _flush);
  }

  void _startEdit() {
    setState(() => _editing = true);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _bodyFocus.requestFocus();
      _body.selection = TextSelection.collapsed(offset: _body.text.length);
    });
  }

  void _stopEdit() {
    _debounce?.cancel();
    _flush();
    FocusScope.of(context).unfocus();
    setState(() => _editing = false);
  }

  Future<void> _delete() async {
    if (!await confirm(context, title: 'Удалить заметку?')) return;
    _deleted = true;
    _debounce?.cancel();
    app.store.deleteNote(widget.noteId);
    if (mounted) Navigator.of(context).maybePop();
  }

  Widget _tool(Palette p, String label, String tip, VoidCallback onTap, {TextStyle? style}) => Tooltip(
        message: tip,
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: () {
            onTap();
            _prev = _body.value;
            _changed();
            setState(() {});
          },
          child: SizedBox(
            width: 48,
            height: 44,
            child: Center(child: Text(label, style: (style ?? const TextStyle()).copyWith(color: p.text, fontSize: style?.fontSize ?? 17))),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    _body.palette = p;
    final n = app.store.note(widget.noteId);
    final pinned = n?.pinned ?? false;
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 760),
            child: Column(children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 12, 12, 4),
                child: Row(children: [
                  IconBox(icon: Icons.arrow_back_ios_new_rounded, tooltip: 'Назад', bare: true, onTap: () => Navigator.of(context).maybePop()),
                  const Spacer(),
                  IconBox(
                    icon: pinned ? Icons.push_pin : Icons.push_pin_outlined,
                    tooltip: pinned ? 'Открепить' : 'Закрепить',
                    bare: true,
                    color: pinned ? p.accent2 : p.muted,
                    onTap: () {
                      _flush();
                      app.store.updateNote(widget.noteId, pinned: !pinned);
                    },
                  ),
                  IconBox(icon: Icons.delete_outline, tooltip: 'Удалить', bare: true, color: p.muted, onTap: _delete),
                  const SizedBox(width: 4),
                  if (_editing)
                    SizedBox(width: 110, child: NeonButton(label: 'Готово', filled: true, height: 44, onTap: _stopEdit))
                  else
                    SizedBox(width: 110, child: NeonButton(label: 'Изменить', height: 44, onTap: _startEdit)),
                ]),
              ),
              Expanded(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    TextField(
                      controller: _title,
                      focusNode: _titleFocus,
                      onChanged: (_) => _changed(),
                      onSubmitted: (_) => _editing ? _bodyFocus.requestFocus() : null,
                      textCapitalization: TextCapitalization.sentences,
                      maxLines: null,
                      textInputAction: TextInputAction.next,
                      style: const TextStyle(fontFamily: display, fontWeight: FontWeight.w500, fontSize: 24, height: 1.3),
                      decoration: InputDecoration(
                        border: InputBorder.none,
                        isCollapsed: true,
                        hintText: 'Название',
                        hintStyle: TextStyle(color: p.muted.withValues(alpha: 0.6)),
                      ),
                    ),
                    const SizedBox(height: 14),
                    if (_editing)
                      TextField(
                        controller: _body,
                        focusNode: _bodyFocus,
                        maxLines: null,
                        minLines: 8,
                        keyboardType: TextInputType.multiline,
                        textCapitalization: TextCapitalization.sentences,
                        style: TextStyle(fontSize: 16, height: 1.5, color: p.text),
                        onChanged: (_) {
                          _body.handleNewline(_prev);
                          _prev = _body.value;
                          _changed();
                        },
                        decoration: InputDecoration(
                          border: InputBorder.none,
                          isCollapsed: true,
                          hintText: 'Текст заметки…',
                          hintStyle: TextStyle(color: p.muted.withValues(alpha: 0.6)),
                        ),
                      )
                    else if (_body.text.trim().isEmpty)
                      InkWell(
                        onTap: _startEdit,
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          child: Text('Нажми, чтобы написать…', style: TextStyle(color: p.muted, fontSize: 16)),
                        ),
                      )
                    else
                      NoteView(
                        body: _body.text,
                        onTapText: _startEdit,
                        onToggle: (line) {
                          _body.text = toggleCheck(_body.text, line);
                          _flush();
                          setState(() {});
                        },
                      ),
                  ]),
                ),
              ),
              if (_editing)
                Container(
                  margin: const EdgeInsets.fromLTRB(20, 4, 20, 16),
                  padding: const EdgeInsets.all(6),
                  decoration: BoxDecoration(color: p.surface, borderRadius: BorderRadius.circular(16), border: Border.all(color: p.border)),
                  child: Row(children: [
                    _tool(p, 'B', 'Жирный', _body.toggleBold, style: const TextStyle(fontWeight: FontWeight.w800)),
                    _tool(p, 'H', 'Заголовок', _body.toggleHeading, style: const TextStyle(fontFamily: display, fontWeight: FontWeight.w700, fontSize: 16)),
                    _tool(p, boxOn, 'Пункт списка с галочкой', _body.toggleCheckbox, style: const TextStyle(fontSize: 20)),
                    const Spacer(),
                    Padding(
                      padding: const EdgeInsets.only(right: 10),
                      child: Text('жирный · заголовок · галочка', style: TextStyle(fontSize: 12, color: p.muted)),
                    ),
                  ]),
                ),
            ]),
          ),
        ),
      ),
    );
  }
}

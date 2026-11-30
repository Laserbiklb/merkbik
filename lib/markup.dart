import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import 'theme.dart';

/// Простая разметка заметок:
///   «# » в начале строки — заголовок, **текст** — жирный,
///   «☐ » / «☑ » в начале строки — пункт чек-листа, ссылки определяются сами.
const boxOff = '☐';
const boxOn = '☑';

final _url = RegExp(r'(https?://[^\s<>]+|www\.[^\s<>]+\.[^\s<>]+)', caseSensitive: false);
final _bold = RegExp(r'\*\*(.+?)\*\*');

bool isCheckLine(String line) => line.startsWith('$boxOff ') || line.startsWith('$boxOn ') || line == boxOff || line == boxOn;
bool isHeadLine(String line) => line.startsWith('# ');

/// Текст без служебных знаков — для карточек, поиска.
String plainText(String body) =>
    body.split('\n').map((l) => isHeadLine(l) ? l.substring(2) : l).join('\n').replaceAllMapped(_bold, (m) => m[1]!);

/// Сколько пунктов чек-листа отмечено: (готово, всего).
(int, int) checkStats(String body) {
  var done = 0, all = 0;
  for (final l in body.split('\n')) {
    if (!isCheckLine(l)) continue;
    all++;
    if (l.startsWith(boxOn)) done++;
  }
  return (done, all);
}

/// Переключить галочку в строке с номером [lineIndex].
String toggleCheck(String body, int lineIndex) {
  final lines = body.split('\n');
  if (lineIndex < 0 || lineIndex >= lines.length) return body;
  final l = lines[lineIndex];
  if (l.startsWith(boxOff)) {
    lines[lineIndex] = boxOn + l.substring(1);
  } else if (l.startsWith(boxOn)) {
    lines[lineIndex] = boxOff + l.substring(1);
  }
  return lines.join('\n');
}

void openLink(String raw) {
  var u = raw;
  // Знаки препинания в конце ссылки к ней не относятся
  while (u.isNotEmpty && '.,;:!?)»"'.contains(u[u.length - 1])) {
    u = u.substring(0, u.length - 1);
  }
  if (!u.toLowerCase().startsWith('http')) u = 'https://$u';
  final uri = Uri.tryParse(u);
  if (uri != null) _launch(uri);
}

/// Сначала пробуем открыть ссылку в её приложении (YouTube, Telegram…),
/// и только если такого нет — в браузере.
Future<void> _launch(Uri uri) async {
  try {
    if (await launchUrl(uri, mode: LaunchMode.externalNonBrowserApplication)) return;
  } catch (_) {}
  try {
    await launchUrl(uri, mode: LaunchMode.externalApplication);
  } catch (_) {}
}

/// Готовый вид заметки: заголовки, жирный, кликабельные ссылки, галочки.
class NoteView extends StatefulWidget {
  const NoteView({super.key, required this.body, required this.onToggle, this.onTapText});
  final String body;
  final ValueChanged<int> onToggle;
  final VoidCallback? onTapText;

  @override
  State<NoteView> createState() => _NoteViewState();
}

class _NoteViewState extends State<NoteView> {
  final List<TapGestureRecognizer> _taps = [];

  @override
  void dispose() {
    for (final t in _taps) {
      t.dispose();
    }
    super.dispose();
  }

  List<InlineSpan> _inline(String text, TextStyle style, Palette p) {
    final spans = <InlineSpan>[];
    void plain(String s, bool bold) {
      var last = 0;
      for (final m in _url.allMatches(s)) {
        if (m.start > last) {
          spans.add(TextSpan(text: s.substring(last, m.start), style: bold ? const TextStyle(fontWeight: FontWeight.w700) : null));
        }
        final link = m[0]!;
        final tap = TapGestureRecognizer()..onTap = () => openLink(link);
        _taps.add(tap);
        spans.add(TextSpan(
          text: link,
          recognizer: tap,
          mouseCursor: SystemMouseCursors.click,
          style: TextStyle(color: p.accent, decoration: TextDecoration.underline, decorationColor: p.accent),
        ));
        last = m.end;
      }
      if (last < s.length) {
        spans.add(TextSpan(text: s.substring(last), style: bold ? const TextStyle(fontWeight: FontWeight.w700) : null));
      }
    }

    var last = 0;
    for (final m in _bold.allMatches(text)) {
      if (m.start > last) plain(text.substring(last, m.start), false);
      plain(m[1]!, true);
      last = m.end;
    }
    if (last < text.length) plain(text.substring(last), false);
    return spans;
  }

  @override
  Widget build(BuildContext context) {
    for (final t in _taps) {
      t.dispose();
    }
    _taps.clear();
    final p = Palette.of(context);
    final base = TextStyle(fontSize: 16, height: 1.5, color: p.text);
    final lines = widget.body.split('\n');
    final children = <Widget>[];
    for (var i = 0; i < lines.length; i++) {
      final l = lines[i];
      if (isCheckLine(l)) {
        final on = l.startsWith(boxOn);
        final text = l.length > 2 ? l.substring(2) : '';
        children.add(InkWell(
          borderRadius: BorderRadius.circular(10),
          onTap: () => widget.onToggle(i),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 44),
            child: Row(children: [
              AnimatedContainer(
                duration: const Duration(milliseconds: 150),
                width: 22,
                height: 22,
                decoration: BoxDecoration(
                  color: on ? p.accent2 : Colors.transparent,
                  border: Border.all(color: p.accent2, width: 2),
                  borderRadius: BorderRadius.circular(7),
                ),
                child: on ? Icon(Icons.check_rounded, size: 16, color: p.onAccent) : null,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Opacity(
                  opacity: on ? 0.55 : 1,
                  child: Text.rich(
                    TextSpan(children: _inline(text, base, p)),
                    style: base.copyWith(decoration: on ? TextDecoration.lineThrough : null),
                  ),
                ),
              ),
            ]),
          ),
        ));
      } else if (isHeadLine(l)) {
        children.add(Padding(
          padding: const EdgeInsets.only(top: 8, bottom: 4),
          child: Text.rich(
            TextSpan(children: _inline(l.substring(2), base, p)),
            style: TextStyle(fontFamily: display, fontSize: 19, fontWeight: FontWeight.w500, color: p.accent, height: 1.35),
          ),
        ));
      } else if (l.trim().isEmpty) {
        children.add(const SizedBox(height: 12));
      } else {
        children.add(Padding(
          padding: const EdgeInsets.symmetric(vertical: 2),
          child: Text.rich(TextSpan(children: _inline(l, base, p)), style: base),
        ));
      }
    }
    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onTap: widget.onTapText,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children),
    );
  }
}

/// Поле редактирования, которое сразу показывает заголовки и жирный текст.
class MarkupController extends TextEditingController {
  MarkupController({super.text});

  Palette palette = Palette.night;

  @override
  TextSpan buildTextSpan({required BuildContext context, TextStyle? style, required bool withComposing}) {
    final p = palette;
    final dim = TextStyle(color: p.muted.withValues(alpha: 0.55));
    final spans = <InlineSpan>[];
    final lines = text.split('\n');
    for (var i = 0; i < lines.length; i++) {
      final l = lines[i];
      final nl = i < lines.length - 1 ? '\n' : '';
      if (isHeadLine(l)) {
        spans.add(TextSpan(text: '# ', style: dim));
        spans.add(TextSpan(
          text: l.substring(2) + nl,
          style: TextStyle(fontFamily: display, fontSize: 19, fontWeight: FontWeight.w500, color: p.accent),
        ));
        continue;
      }
      var rest = l;
      if (isCheckLine(l)) {
        spans.add(TextSpan(text: l.substring(0, 1), style: TextStyle(color: p.accent2, fontWeight: FontWeight.w700)));
        rest = l.substring(1);
      }
      var last = 0;
      for (final m in _bold.allMatches(rest)) {
        if (m.start > last) spans.add(TextSpan(text: rest.substring(last, m.start)));
        spans.add(TextSpan(text: '**', style: dim));
        spans.add(TextSpan(text: m[1], style: const TextStyle(fontWeight: FontWeight.w700)));
        spans.add(TextSpan(text: '**', style: dim));
        last = m.end;
      }
      spans.add(TextSpan(text: rest.substring(last) + nl));
    }
    return TextSpan(style: style, children: spans);
  }

  (int, int) _lineBounds(int offset) {
    final t = text;
    final o = offset.clamp(0, t.length);
    final start = o == 0 ? 0 : t.lastIndexOf('\n', o - 1) + 1;
    var end = t.indexOf('\n', o);
    if (end < 0) end = t.length;
    return (start, end);
  }

  void _replace(int start, int end, String with_, int cursor) {
    value = TextEditingValue(
      text: text.replaceRange(start, end, with_),
      selection: TextSelection.collapsed(offset: cursor),
    );
  }

  /// Кнопка «B»: обернуть выделение в ** или снять.
  void toggleBold() {
    final sel = selection;
    if (!sel.isValid) return;
    final t = text;
    if (sel.isCollapsed) {
      _replace(sel.start, sel.start, '****', sel.start + 2);
      return;
    }
    final inner = t.substring(sel.start, sel.end);
    final wrapped = sel.start >= 2 && sel.end + 2 <= t.length && t.substring(sel.start - 2, sel.start) == '**' && t.substring(sel.end, sel.end + 2) == '**';
    if (wrapped) {
      value = TextEditingValue(
        text: t.replaceRange(sel.start - 2, sel.end + 2, inner),
        selection: TextSelection(baseOffset: sel.start - 2, extentOffset: sel.end - 2),
      );
    } else {
      value = TextEditingValue(
        text: t.replaceRange(sel.start, sel.end, '**$inner**'),
        selection: TextSelection(baseOffset: sel.start + 2, extentOffset: sel.end + 2),
      );
    }
  }

  void _togglePrefix(String prefix, List<String> strip) {
    final sel = selection;
    final o = sel.isValid ? sel.start : text.length;
    final (start, end) = _lineBounds(o);
    final line = text.substring(start, end);
    if (line.startsWith(prefix)) {
      _replace(start, end, line.substring(prefix.length), (o - prefix.length).clamp(start, text.length));
      return;
    }
    var clean = line;
    var removed = 0;
    for (final s in strip) {
      if (clean.startsWith(s)) {
        clean = clean.substring(s.length);
        removed = s.length;
        break;
      }
    }
    _replace(start, end, prefix + clean, o - removed + prefix.length);
  }

  /// Кнопка «H»: сделать строку заголовком или обычной.
  void toggleHeading() => _togglePrefix('# ', const ['$boxOff ', '$boxOn ']);

  /// Кнопка чек-листа: добавить или убрать галочку у строки.
  void toggleCheckbox() {
    final sel = selection;
    final o = sel.isValid ? sel.start : text.length;
    final (start, end) = _lineBounds(o);
    final line = text.substring(start, end);
    if (line.startsWith('$boxOn ')) {
      _replace(start, end, line.substring(2), (o - 2).clamp(start, text.length));
    } else {
      _togglePrefix('$boxOff ', const ['# ']);
    }
  }

  /// Enter в чек-листе продолжает список; Enter на пустом пункте — заканчивает.
  void handleNewline(TextEditingValue before) {
    final now = value;
    if (!now.selection.isCollapsed || now.text.length != before.text.length + 1) return;
    final o = now.selection.start;
    if (o < 1 || now.text[o - 1] != '\n') return;
    final prevStart = o - 1 == 0 ? 0 : now.text.lastIndexOf('\n', o - 2) + 1;
    final prev = now.text.substring(prevStart, o - 1);
    if (!isCheckLine(prev)) return;
    if (prev.trim().length <= 1) {
      // пустой пункт: убираем его вместе с новой строкой
      _replace(prevStart, o, '', prevStart);
    } else {
      _replace(o, o, '$boxOff ', o + 2);
    }
  }
}

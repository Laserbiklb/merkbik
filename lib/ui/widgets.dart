import 'package:material_ui/material_ui.dart';

import '../theme.dart';

/// Квадратная кнопка с иконкой (44×44), как в шапке.
class IconBox extends StatelessWidget {
  const IconBox({super.key, required this.icon, required this.tooltip, required this.onTap, this.color, this.bare = false});
  final IconData icon;
  final String tooltip;
  final VoidCallback? onTap;
  final Color? color;
  final bool bare;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return Tooltip(
      message: tooltip,
      child: Material(
        color: bare ? Colors.transparent : p.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: bare ? BorderSide.none : BorderSide(color: p.border),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: SizedBox(width: 44, height: 44, child: Icon(icon, size: 21, color: color ?? p.text)),
        ),
      ),
    );
  }
}

/// Карточка-блок в настройках.
class Panel extends StatelessWidget {
  const Panel({super.key, required this.children, this.gap = 10});
  final List<Widget> children;
  final double gap;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: p.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: p.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var i = 0; i < children.length; i++) ...[if (i > 0) SizedBox(height: gap), children[i]],
        ],
      ),
    );
  }
}

/// Кнопка в стиле Merkbik: залитая неоном или с рамкой.
class NeonButton extends StatelessWidget {
  const NeonButton({super.key, required this.label, required this.onTap, this.filled = false, this.color, this.height = 46});
  final String label;
  final VoidCallback? onTap;
  final bool filled;
  final Color? color;
  final double height;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final c = color ?? p.accent;
    return Container(
      height: height,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12),
        boxShadow: filled && onTap != null ? p.glow(c, strength: 0.8) : null,
      ),
      child: Material(
        color: filled ? c : Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: filled ? BorderSide.none : BorderSide(color: c),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Center(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Text(
                label,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                  color: filled ? (c == p.danger ? Colors.white : p.onAccent) : c,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

Future<bool> confirm(BuildContext context, {required String title, String? text, String yes = 'Удалить', bool danger = true}) async {
  final p = Palette.of(context);
  final r = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(title, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600)),
      content: text == null ? null : Text(text, style: TextStyle(color: p.muted, height: 1.4)),
      actionsPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
      actions: [
        Row(children: [
          Expanded(child: NeonButton(label: 'Отмена', color: p.muted, onTap: () => Navigator.pop(ctx, false))),
          const SizedBox(width: 10),
          Expanded(
            child: NeonButton(label: yes, filled: true, color: danger ? p.danger : p.accent, onTap: () => Navigator.pop(ctx, true)),
          ),
        ]),
      ],
    ),
  );
  return r == true;
}

/// Диалог с одним полем ввода. Возвращает текст или null.
Future<String?> promptText(BuildContext context,
    {required String title, String initial = '', String hint = '', String ok = 'Сохранить', String? note, bool caps = false}) {
  final ctl = TextEditingController(text: initial);
  final p = Palette.of(context);
  return showDialog<String>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(title, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600)),
      content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (note != null) ...[Text(note, style: TextStyle(color: p.muted, fontSize: 14, height: 1.4)), const SizedBox(height: 12)],
        TextField(
          controller: ctl,
          autofocus: true,
          minLines: 1,
          maxLines: caps ? 1 : 4,
          textCapitalization: caps ? TextCapitalization.characters : TextCapitalization.sentences,
          onSubmitted: (v) => Navigator.pop(ctx, v),
          decoration: fieldDecoration(p, hint),
        ),
      ]),
      actionsPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
      actions: [
        Row(children: [
          Expanded(child: NeonButton(label: 'Отмена', color: p.muted, onTap: () => Navigator.pop(ctx))),
          const SizedBox(width: 10),
          Expanded(child: NeonButton(label: ok, filled: true, onTap: () => Navigator.pop(ctx, ctl.text))),
        ]),
      ],
    ),
  );
}

InputDecoration fieldDecoration(Palette p, String hint, {bool active = false}) {
  OutlineInputBorder b(Color c) => OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide(color: c));
  return InputDecoration(
    hintText: hint,
    hintStyle: TextStyle(color: p.muted),
    filled: true,
    fillColor: p.surface,
    contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
    enabledBorder: b(active ? p.accent : p.border),
    focusedBorder: b(p.accent),
  );
}

void toast(BuildContext context, String text) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(text), duration: const Duration(seconds: 3)));
}

import 'package:material_ui/material_ui.dart';

import '../app.dart';
import '../models.dart';
import '../theme.dart';
import 'widgets.dart';

/// Первый запуск: начать с нуля или подключиться по коду.
class Onboarding extends StatelessWidget {
  const Onboarding({super.key});

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 400),
            child: Padding(
              padding: const EdgeInsets.all(28),
              child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Text(
                  'Merkbik',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontFamily: display, fontWeight: FontWeight.w700, fontSize: 40, color: p.accent, shadows: p.textGlow(p.accent)),
                ),
                const SizedBox(height: 12),
                Text('Задачи и заметки\nна телефоне и компьютере', textAlign: TextAlign.center, style: TextStyle(color: p.muted, fontSize: 16, height: 1.5)),
                const SizedBox(height: 48),
                NeonButton(label: 'Начать', filled: true, height: 54, onTap: () => app.sync.useCode(newSyncCode())),
                const SizedBox(height: 12),
                NeonButton(label: 'У меня есть код', height: 54, color: p.accent2, onTap: () => enterCode(context)),
                const SizedBox(height: 20),
                Text(
                  '«Начать» — если это первое устройство.\nКод для второго появится в настройках.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: p.muted, fontSize: 13, height: 1.5),
                ),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}

/// Диалог ввода кода с другого устройства. true, если код принят.
Future<bool> enterCode(BuildContext context, {String? note}) async {
  final raw = await promptText(context, title: 'Код синхронизации', hint: 'MERK-XXXX-XXXX-XXXX', ok: 'Подключить', note: note, caps: true);
  if (raw == null || raw.trim().isEmpty) return false;
  final code = normalizeCode(raw);
  if (code == null) {
    if (context.mounted) toast(context, 'Код выглядит не так: нужно MERK и ещё 12 букв и цифр');
    return false;
  }
  app.sync.useCode(code);
  return true;
}

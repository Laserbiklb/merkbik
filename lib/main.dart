import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';

import 'app.dart';
import 'desktop.dart';
import 'reminder.dart';
import 'store.dart';
import 'sync.dart';
import 'theme.dart';
import 'ui/home.dart';
import 'ui/onboarding.dart';
import 'updater.dart';

Future<void> main(List<String> args) async {
  WidgetsFlutterBinding.ensureInitialized();
  final dir = await getApplicationSupportDirectory();
  if (Desktop.isDesktop && await Desktop.isSecondInstance(dir)) exit(0);

  final store = await Store.load(File('${dir.path}${Platform.pathSeparator}merkbik.json'));
  final sync = SyncService(store);
  final reminder = Reminder(store);
  app = App(store, sync, reminder);
  store.onLocalChange = () {
    sync.poke();
    reminder.changed();
  };
  // Правки с другого устройства тоже меняют текст напоминания
  store.addListener(reminder.changed);

  if (Desktop.isDesktop) {
    await Desktop.instance.init(hidden: args.contains('--autostart'));
    if (!store.autostartAsked) {
      await Desktop.instance.setAutostart(true);
      store.setAutostartAsked();
    }
    Desktop.onFocus = (f) {
      sync.foreground = f;
      if (f) sync.syncNow();
    };
  }
  await Updater.init();
  runApp(const MerkbikApp());
  await reminder.init();
  sync.start();
}

class MerkbikApp extends StatelessWidget {
  const MerkbikApp({super.key});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: app.store,
      builder: (context, _) => MaterialApp(
        title: 'Merkbik',
        debugShowCheckedModeBanner: false,
        theme: Palette.day.theme(),
        darkTheme: Palette.night.theme(),
        themeMode: switch (app.store.theme) {
          ThemeChoice.dark => ThemeMode.dark,
          ThemeChoice.light => ThemeMode.light,
          ThemeChoice.system => ThemeMode.system,
        },
        locale: const Locale('ru'),
        supportedLocales: const [Locale('ru')],
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        home: app.store.code == null ? const Onboarding() : const Home(),
      ),
    );
  }
}

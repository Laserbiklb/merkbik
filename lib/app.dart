import 'reminder.dart';
import 'store.dart';
import 'sync.dart';

/// Сервисы приложения, доступные всем экранам.
class App {
  App(this.store, this.sync, this.reminder);
  final Store store;
  final SyncService sync;
  final Reminder reminder;
}

late App app;

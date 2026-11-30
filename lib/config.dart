/// Настройки проекта. Project ID берётся из консоли Firebase.
class Config {
  /// Идентификатор проекта Firebase (пусто = синхронизация выключена).
  static const firebaseProjectId = 'merkbik';

  /// Репозиторий, откуда приложение берёт обновления.
  static const githubRepo = 'Laserbiklb/merkbik';

  static bool get syncConfigured => firebaseProjectId.isNotEmpty;
}

/// Build settings, passed with `--dart-define`.
abstract final class Config {
  static const projectId = int.fromEnvironment('ANYTHINK_PROJECT_ID');

  static const apiUrl = String.fromEnvironment(
    'ANYTHINK_API_URL',
    defaultValue: 'https://api.my.anythink.cloud',
  );

  /// Without a project the app runs on an in-memory server, so it can be tried
  /// with no account. Nothing is saved in that mode.
  static const isOffline = projectId == 0;
}

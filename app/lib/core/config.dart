/// Address of the PHP API, chosen at build time:
///   flutter build apk --release --dart-define=API_BASE_URL=https://your-host/api
/// There is deliberately no default, so a release can never point at localhost by accident.
class AppConfig {
  static const String apiBaseUrl = String.fromEnvironment('API_BASE_URL');

  static bool get isConfigured => apiBaseUrl.isNotEmpty;
}

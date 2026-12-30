/// Runtime configuration for the Kioku coordination & signalling backend.
///
/// Provide via `--dart-define=KIOKU_API_URL=https://your-worker.workers.dev`.
/// Never hardcode credentials, secrets, or production media storage endpoints.
library;

class KiokuApiConfig {
  KiokuApiConfig._();

  static const String baseUrl = String.fromEnvironment('KIOKU_API_URL', defaultValue: '');

  static bool get isConfigured => baseUrl.trim().isNotEmpty;

  static Uri endpoint(String path, [Map<String, String>? queryParameters]) {
    final normalizedBase = baseUrl.endsWith('/')
        ? baseUrl.substring(0, baseUrl.length - 1)
        : baseUrl;
    final normalizedPath = path.startsWith('/') ? path : '/$path';
    return Uri.parse('$normalizedBase$normalizedPath')
        .replace(queryParameters: queryParameters);
  }
}

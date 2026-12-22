/// Centralized network endpoints and domain configurations for TindaGrid
class ApiConstants {
  /// Root domain for public frontstore and storefront URLs
  static const String rootDomain = 'tindagrid.us.ci';

  /// Production API Gateway endpoint
  static const String productionBaseUrl = 'https://api.tindagrid.us.ci';

  /// Local development fallback endpoint
  static const String localBaseUrl = 'http://localhost:3000';

  /// Optional override via --dart-define=API_BASE_URL=http://localhost:3000
  static const String _envBaseUrl = String.fromEnvironment(
    'API_BASE_URL',
    defaultValue: '',
  );

  /// Returns the appropriate base URL (defaults to live Fly.io API so mobile debug
  /// and Web POS talk to the same backend; override with --dart-define=API_BASE_URL=...)
  static String get defaultBaseUrl {
    if (_envBaseUrl.isNotEmpty) {
      return _envBaseUrl;
    }
    return productionBaseUrl;
  }

  /// Google OAuth Web Client ID passed via --dart-define=GOOGLE_WEB_CLIENT_ID=...
  static const String googleWebClientId = String.fromEnvironment(
    'GOOGLE_WEB_CLIENT_ID',
    defaultValue: '23143710041-qpummahbs69u4ek2lehpptk3h6gp57tf.apps.googleusercontent.com',
  );

  /// Frontstore web page base URL for a given store slug
  static String storefrontUrl(String slug) => 'https://$rootDomain/$slug';
}

import 'package:flutter/foundation.dart';

enum AppEnvironmentType {
  development('Development (Local PC)', 'http://10.0.2.2:3000'),
  production('Production (Supabase Cloud)', 'https://your-project-ref.supabase.co/functions/v1');

  final String label;
  final String defaultUrl;
  const AppEnvironmentType(this.label, this.defaultUrl);
}

class AppEnvironment {
  // Supabase Production Edge Functions Base URL (replace with your project ref)
  static const String productionBaseUrl = 'https://your-project-ref.supabase.co/functions/v1';
  static const String developmentBaseUrl = 'http://10.0.2.2:3000';

  /// Returns the current active environment type based on build mode.
  /// Release APK defaults strictly to Production HTTPS.
  static AppEnvironmentType get currentEnvironment {
    return AppEnvironmentType.production;
  }

  /// Returns the authoritative base URL.
  static String get defaultBaseUrl {
    return productionBaseUrl;
  }

  /// Verifies whether cleartext HTTP is permitted.
  /// Cleartext HTTP is allowed ONLY in Debug builds for local development.
  /// Release builds enforce HTTPS strictly.
  static bool isUrlAllowed(String url) {
    if (kReleaseMode && url.startsWith('http://')) {
      return false;
    }
    return true;
  }
}

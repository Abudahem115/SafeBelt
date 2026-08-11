import 'package:flutter/foundation.dart';

enum AppEnvironmentType {
  development('Development (Local PC)', 'http://10.0.2.2:3000'),
  production('Production (Railway Cloud)', 'https://safebelt-production.up.railway.app');

  final String label;
  final String defaultUrl;
  const AppEnvironmentType(this.label, this.defaultUrl);
}

class AppEnvironment {
  // Production Railway HTTPS backend URL (overrideable via environment variables / settings)
  static const String productionBaseUrl = 'https://safebelt-production.up.railway.app';
  static const String developmentBaseUrl = 'http://10.0.2.2:3000';

  /// Returns the current active environment type based on build mode.
  /// Release APK defaults strictly to Production HTTPS.
  static AppEnvironmentType get currentEnvironment {
    if (kReleaseMode) {
      return AppEnvironmentType.production;
    }
    return AppEnvironmentType.development;
  }

  /// Returns the authoritative base URL.
  static String get defaultBaseUrl {
    return currentEnvironment.defaultUrl;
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

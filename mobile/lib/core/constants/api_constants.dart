import '../config/app_environment.dart';

class ApiConstants {
  static String get defaultBaseUrl => AppEnvironment.defaultBaseUrl;
  static const String emergencyEndpoint = '/api/v1/emergency';
  static const String defaultDeviceId = 'SB-001';
  static const String defaultAuthToken = 'YOUR_API_BEARER_TOKEN';
  static const Duration requestTimeout = Duration(seconds: 15);
}

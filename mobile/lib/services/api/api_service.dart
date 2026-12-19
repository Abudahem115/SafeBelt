import 'package:dio/dio.dart';
import '../../core/config/app_environment.dart';
import '../../core/constants/api_constants.dart';
import '../../models/emergency_event.dart';
import '../../models/emergency_location.dart';
import '../storage/storage_service.dart';

class EmergencyApiResponse {
  final bool ok;
  final bool duplicate;
  final bool delivered;
  final String eventId;
  final String? error;

  const EmergencyApiResponse({
    required this.ok,
    required this.duplicate,
    required this.delivered,
    required this.eventId,
    this.error,
  });

  factory EmergencyApiResponse.fromJson(Map<String, dynamic> json) {
    return EmergencyApiResponse(
      ok: json['ok'] as bool? ?? false,
      duplicate: json['duplicate'] as bool? ?? false,
      delivered: json['delivered'] as bool? ?? false,
      eventId: json['eventId'] as String? ?? '',
      error: json['error'] as String?,
    );
  }
}

class ApiService {
  final Dio _dio;
  final StorageService _storageService;

  ApiService({
    Dio? dio,
    StorageService? storageService,
  })  : _dio = dio ?? Dio(),
        _storageService = storageService ?? StorageService() {
    _dio.options.connectTimeout = ApiConstants.requestTimeout;
    _dio.options.receiveTimeout = ApiConstants.requestTimeout;
  }

  Future<EmergencyApiResponse> sendEmergency({
    required EmergencyEvent event,
    required EmergencyLocation location,
    String? overrideBaseUrl,
    String? overrideDeviceId,
    String? overrideAuthToken,
  }) async {
    var baseUrl = overrideBaseUrl ?? await _storageService.getBaseUrl() ?? ApiConstants.defaultBaseUrl;

    // Enforce Supabase Cloud HTTPS URL and override any old local emulator URLs
    if (baseUrl.contains('10.0.2.2') || baseUrl.contains('localhost') || !AppEnvironment.isUrlAllowed(baseUrl)) {
      baseUrl = AppEnvironment.productionBaseUrl;
    }

    final deviceId = overrideDeviceId ?? await _storageService.getDeviceId() ?? ApiConstants.defaultDeviceId;
    final token = overrideAuthToken ?? await _storageService.getAuthToken() ?? ApiConstants.defaultAuthToken;

    // Resolve endpoint path depending on whether endpoint is Supabase Edge Function or Express backend
    final endpoint = (baseUrl.contains('supabase.co') || baseUrl.contains('functions/v1'))
        ? '/emergency'
        : ApiConstants.emergencyEndpoint;

    final url = baseUrl.endsWith('/')
        ? '$baseUrl${endpoint.substring(1)}'
        : '$baseUrl$endpoint';

    final payload = {
      'deviceId': deviceId,
      'eventId': event.eventId,
      'eventType': event.type.wireName,
      'batteryPercentage': event.batteryPercentage,
      'receivedAt': event.receivedAt.toIso8601String(),
      'location': location.toJson(),
    };

    try {
      final response = await _dio.post(
        url,
        data: payload,
        options: Options(
          headers: {
            'Authorization': 'Bearer $token',
            'Content-Type': 'application/json',
          },
        ),
      );

      if (response.statusCode == 200 && response.data != null) {
        final data = response.data is Map<String, dynamic>
            ? response.data
            : (response.data is String ? Map<String, dynamic>.from(response.data) : {});
        return EmergencyApiResponse.fromJson(data);
      } else {
        return EmergencyApiResponse(
          ok: false,
          duplicate: false,
          delivered: false,
          eventId: event.eventId,
          error: 'Server returned status code ${response.statusCode}',
        );
      }
    } on DioException catch (e) {
      String errMsg = 'Network request failed';
      if (e.response != null && e.response?.data != null) {
        if (e.response?.data is Map && e.response?.data['error'] != null) {
          errMsg = e.response?.data['error'].toString() ?? errMsg;
        }
      } else if (e.message != null) {
        errMsg = e.message!;
      }
      return EmergencyApiResponse(
        ok: false,
        duplicate: false,
        delivered: false,
        eventId: event.eventId,
        error: errMsg,
      );
    } catch (e) {
      return EmergencyApiResponse(
        ok: false,
        duplicate: false,
        delivered: false,
        eventId: event.eventId,
        error: e.toString(),
      );
    }
  }
}

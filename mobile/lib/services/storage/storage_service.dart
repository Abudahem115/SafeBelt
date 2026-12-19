import 'dart:convert';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../core/constants/api_constants.dart';
import '../../models/emergency_event.dart';
import '../../models/emergency_location.dart';

class PendingEmergencyItem {
  final EmergencyEvent event;
  final EmergencyLocation location;
  final String state;

  PendingEmergencyItem({
    required this.event,
    required this.location,
    required this.state,
  });

  Map<String, dynamic> toJson() => {
        'event': event.toJson(),
        'location': location.toJson(),
        'state': state,
      };

  factory PendingEmergencyItem.fromJson(Map<String, dynamic> json) {
    return PendingEmergencyItem(
      event: EmergencyEvent.fromJson(json['event'] as Map<String, dynamic>),
      location: EmergencyLocation.fromJson(json['location'] as Map<String, dynamic>),
      state: json['state'] as String,
    );
  }
}

class StorageService {
  final FlutterSecureStorage _secureStorage = const FlutterSecureStorage();
  static const String _keyToken = 'safebelt_api_token';
  static const String _keyBaseUrl = 'safebelt_base_url';
  static const String _keyDeviceId = 'safebelt_device_id';
  static const String _keyLastBleDevice = 'safebelt_last_ble_device_id';
  static const String _keyPendingQueue = 'safebelt_pending_emergencies';
  static const String _keyEventHistory = 'safebelt_event_history';

  Future<void> saveAuthToken(String token) async {
    await _secureStorage.write(key: _keyToken, value: token);
  }

  Future<String?> getAuthToken() async {
    final token = await _secureStorage.read(key: _keyToken);
    if (token == null || token.trim().isEmpty) {
      await saveAuthToken(ApiConstants.defaultAuthToken);
      return ApiConstants.defaultAuthToken;
    }
    return token.trim();
  }

  Future<void> saveBaseUrl(String url) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_keyBaseUrl, url);
  }

  Future<String?> getBaseUrl() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_keyBaseUrl);
  }

  Future<void> saveDeviceId(String deviceId) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_keyDeviceId, deviceId);
  }

  Future<String?> getDeviceId() async {
    final prefs = await SharedPreferences.getInstance();
    final devId = prefs.getString(_keyDeviceId);
    if (devId == null || devId.trim().isEmpty) {
      await saveDeviceId(ApiConstants.defaultDeviceId);
      return ApiConstants.defaultDeviceId;
    }
    return devId.trim();
  }

  Future<void> saveLastBleDeviceId(String remoteId) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_keyLastBleDevice, remoteId);
  }

  Future<String?> getLastBleDeviceId() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_keyLastBleDevice);
  }


  Future<void> savePendingQueue(List<PendingEmergencyItem> items) async {
    final prefs = await SharedPreferences.getInstance();
    final jsonList = items.map((i) => i.toJson()).toList();
    await prefs.setString(_keyPendingQueue, jsonEncode(jsonList));
  }

  Future<List<PendingEmergencyItem>> getPendingQueue() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_keyPendingQueue);
    if (raw == null || raw.isEmpty) return [];
    try {
      final List<dynamic> list = jsonDecode(raw);
      return list.map((item) => PendingEmergencyItem.fromJson(item as Map<String, dynamic>)).toList();
    } catch (_) {
      return [];
    }
  }

  Future<void> saveEventHistory(List<PendingEmergencyItem> items) async {
    final prefs = await SharedPreferences.getInstance();
    final jsonList = items.map((i) => i.toJson()).toList();
    await prefs.setString(_keyEventHistory, jsonEncode(jsonList));
  }

  Future<List<PendingEmergencyItem>> getEventHistory() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_keyEventHistory);
    if (raw == null || raw.isEmpty) return [];
    try {
      final List<dynamic> list = jsonDecode(raw);
      return list.map((item) => PendingEmergencyItem.fromJson(item as Map<String, dynamic>)).toList();
    } catch (_) {
      return [];
    }
  }
}

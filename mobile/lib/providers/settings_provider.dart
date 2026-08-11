import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/config/app_environment.dart';
import '../core/constants/api_constants.dart';
import '../services/storage/storage_service.dart';

class SettingsState {
  final Locale locale;
  final String baseUrl;
  final String deviceId;
  final String authToken;
  final bool isDeveloperMode;

  const SettingsState({
    required this.locale,
    required this.baseUrl,
    required this.deviceId,
    required this.authToken,
    required this.isDeveloperMode,
  });

  SettingsState copyWith({
    Locale? locale,
    String? baseUrl,
    String? deviceId,
    String? authToken,
    bool? isDeveloperMode,
  }) {
    return SettingsState(
      locale: locale ?? this.locale,
      baseUrl: baseUrl ?? this.baseUrl,
      deviceId: deviceId ?? this.deviceId,
      authToken: authToken ?? this.authToken,
      isDeveloperMode: isDeveloperMode ?? this.isDeveloperMode,
    );
  }
}

class SettingsNotifier extends StateNotifier<SettingsState> {
  final StorageService _storageService;

  SettingsNotifier(this._storageService)
      : super(SettingsState(
          locale: const Locale('en'),
          baseUrl: AppEnvironment.defaultBaseUrl,
          deviceId: ApiConstants.defaultDeviceId,
          authToken: ApiConstants.defaultAuthToken,
          isDeveloperMode: false,
        )) {
    _loadSettings();
  }

  Future<void> _loadSettings() async {
    final lang = await _storageService.getLanguageCode() ?? 'en';
    final url = await _storageService.getBaseUrl() ?? AppEnvironment.defaultBaseUrl;
    final devId = await _storageService.getDeviceId() ?? ApiConstants.defaultDeviceId;
    final token = await _storageService.getAuthToken() ?? ApiConstants.defaultAuthToken;

    state = state.copyWith(
      locale: Locale(lang),
      baseUrl: url,
      deviceId: devId,
      authToken: token,
    );
  }

  Future<void> setLanguage(String languageCode) async {
    await _storageService.saveLanguageCode(languageCode);
    state = state.copyWith(locale: Locale(languageCode));
  }

  Future<void> setBaseUrl(String url) async {
    await _storageService.saveBaseUrl(url);
    state = state.copyWith(baseUrl: url);
  }

  Future<void> setDeviceId(String deviceId) async {
    await _storageService.saveDeviceId(deviceId);
    state = state.copyWith(deviceId: deviceId);
  }

  Future<void> setAuthToken(String token) async {
    await _storageService.saveAuthToken(token);
    state = state.copyWith(authToken: token);
  }

  void toggleDeveloperMode(bool enabled) {
    state = state.copyWith(isDeveloperMode: enabled);
  }
}

final storageServiceProvider = Provider<StorageService>((ref) => StorageService());

final settingsProvider = StateNotifierProvider<SettingsNotifier, SettingsState>((ref) {
  final storage = ref.watch(storageServiceProvider);
  return SettingsNotifier(storage);
});

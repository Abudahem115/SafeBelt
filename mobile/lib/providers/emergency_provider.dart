import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/enums/ble_connection_state.dart';
import '../repositories/emergency_repository.dart';
import '../services/api/api_service.dart';
import '../services/location/location_service.dart';
import 'ble_provider.dart';
import 'settings_provider.dart';

final locationServiceProvider = Provider<LocationService>((ref) => LocationService());
final apiServiceProvider = Provider<ApiService>((ref) => ApiService());

final emergencyRepositoryProvider = Provider<EmergencyRepository>((ref) {
  final bleManager = ref.watch(bleManagerProvider);
  final locationService = ref.watch(locationServiceProvider);
  final apiService = ref.watch(apiServiceProvider);
  final storageService = ref.watch(storageServiceProvider);

  final repository = EmergencyRepository(
    bleManager: bleManager,
    locationService: locationService,
    apiService: apiService,
    storageService: storageService,
  );

  // Listen to BLE emergency notifications from ESP32
  bleManager.emergencyEventStream.listen((event) {
    repository.processEmergency(event);
  });

  // Listen to BLE reconnect events to retry pending ACK / uploads
  bleManager.connectionStateStream.listen((state) {
    if (state == BleConnectionState.connected) {
      repository.retryPendingUploads();
    }
  });

  return repository;
});

final activeEmergencyProvider = StreamProvider<ActiveEmergencyProgress>((ref) {
  final repository = ref.watch(emergencyRepositoryProvider);
  return repository.progressStream;
});

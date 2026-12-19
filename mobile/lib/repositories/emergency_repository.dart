import 'dart:async';
import '../core/enums/emergency_state.dart';
import '../models/emergency_event.dart';
import '../models/emergency_location.dart';
import '../services/api/api_service.dart';
import '../services/ble/safebelt_ble_manager.dart';
import '../services/location/location_service.dart';
import '../services/storage/storage_service.dart';

class ActiveEmergencyProgress {
  final EmergencyEvent event;
  final EmergencyLocation location;
  final EmergencyState state;
  final String? errorMessage;
  final DateTime updatedAt;

  ActiveEmergencyProgress({
    required this.event,
    required this.location,
    required this.state,
    this.errorMessage,
    DateTime? updatedAt,
  }) : updatedAt = updatedAt ?? DateTime.now();

  ActiveEmergencyProgress copyWith({
    EmergencyState? state,
    EmergencyLocation? location,
    String? errorMessage,
  }) {
    return ActiveEmergencyProgress(
      event: event,
      location: location ?? this.location,
      state: state ?? this.state,
      errorMessage: errorMessage ?? this.errorMessage,
      updatedAt: DateTime.now(),
    );
  }
}

class EmergencyRepository {
  final SafebeltBleManager bleManager;
  final LocationService locationService;
  final ApiService apiService;
  final StorageService storageService;

  final StreamController<ActiveEmergencyProgress> _progressController = StreamController.broadcast();
  final List<PendingEmergencyItem> _eventHistory = [];
  final Set<String> _processedEventIds = {};

  Stream<ActiveEmergencyProgress> get progressStream => _progressController.stream;
  List<PendingEmergencyItem> get eventHistory => List.unmodifiable(_eventHistory);

  EmergencyRepository({
    required this.bleManager,
    required this.locationService,
    required this.apiService,
    required this.storageService,
  }) {
    _initHistory();
  }

  Future<void> _initHistory() async {
    final history = await storageService.getEventHistory();
    _eventHistory.addAll(history);
    for (final item in history) {
      _processedEventIds.add(item.event.eventId);
    }
  }

  Future<void> processEmergency(EmergencyEvent event) async {
    // 1. Mobile Deduplication Check
    if (_processedEventIds.contains(event.eventId)) {
      // If already processed and acked, re-send ACK directly to satisfy ESP32 retry
      final existingItem = _eventHistory.firstWhere((i) => i.event.eventId == event.eventId, orElse: () => PendingEmergencyItem(event: event, location: EmergencyLocation.unavailable(), state: EmergencyState.acked.name));
      if (existingItem.state == EmergencyState.acked.name || existingItem.state == EmergencyState.waitingBleAck.name) {
        await bleManager.writeAck(event.toAckString());
      }
      return;
    }

    _processedEventIds.add(event.eventId);

    // Initial State: RECEIVED
    var location = EmergencyLocation.unavailable();
    var progress = ActiveEmergencyProgress(
      event: event,
      location: location,
      state: EmergencyState.received,
    );
    _progressController.add(progress);

    // 2. Acquire GPS Location
    progress = progress.copyWith(state: EmergencyState.locationAcquiring);
    _progressController.add(progress);

    location = await locationService.acquireEmergencyLocation();
    progress = progress.copyWith(
      location: location,
      state: EmergencyState.readyToUpload,
    );
    _progressController.add(progress);

    // 3. Save to local persistent pending store
    final pendingItem = PendingEmergencyItem(
      event: event,
      location: location,
      state: EmergencyState.readyToUpload.name,
    );
    _saveToHistory(pendingItem);

    // 4. Send to Backend API
    await uploadEmergency(progress);
  }

  Future<void> uploadEmergency(ActiveEmergencyProgress currentProgress) async {
    var progress = currentProgress.copyWith(state: EmergencyState.uploading);
    _progressController.add(progress);

    final response = await apiService.sendEmergency(
      event: progress.event,
      location: progress.location,
    );

    if (response.ok && response.delivered) {
      // Backend accepted & delivered LINE emergency!
      progress = progress.copyWith(state: EmergencyState.backendAccepted);
      _progressController.add(progress);

      // Now safe to ACK ESP32!
      progress = progress.copyWith(state: EmergencyState.waitingBleAck);
      _progressController.add(progress);

      final ackSuccess = await bleManager.writeAck(progress.event.toAckString());

      if (ackSuccess) {
        progress = progress.copyWith(state: EmergencyState.acked);
      } else {
        // BLE temporarily disconnected, will retry ACK on reconnect
        progress = progress.copyWith(state: EmergencyState.waitingBleAck);
      }

      _updateHistoryState(progress.event.eventId, progress.state.name);
      _progressController.add(progress);
    } else {
      // Upload or LINE delivery failed -> Store as WAITING_NETWORK
      progress = progress.copyWith(
        state: EmergencyState.waitingNetwork,
        errorMessage: response.error ?? 'Delivery failed. Will retry when connected.',
      );
      _updateHistoryState(progress.event.eventId, progress.state.name);
      _progressController.add(progress);
    }
  }

  Future<void> retryPendingUploads() async {
    final pending = await storageService.getPendingQueue();
    for (final item in pending) {
      if (item.state == EmergencyState.waitingNetwork.name || item.state == EmergencyState.failed.name) {
        final progress = ActiveEmergencyProgress(
          event: item.event,
          location: item.location,
          state: EmergencyState.readyToUpload,
        );
        await uploadEmergency(progress);
      } else if (item.state == EmergencyState.waitingBleAck.name) {
        final ackSent = await bleManager.writeAck(item.event.toAckString());
        if (ackSent) {
          _updateHistoryState(item.event.eventId, EmergencyState.acked.name);
        }
      }
    }
  }

  void _saveToHistory(PendingEmergencyItem item) {
    _eventHistory.insert(0, item);
    storageService.saveEventHistory(_eventHistory);
  }

  void _updateHistoryState(String eventId, String newState) {
    final index = _eventHistory.indexWhere((i) => i.event.eventId == eventId);
    if (index >= 0) {
      final old = _eventHistory[index];
      _eventHistory[index] = PendingEmergencyItem(
        event: old.event,
        location: old.location,
        state: newState,
      );
      storageService.saveEventHistory(_eventHistory);
    }
  }
}

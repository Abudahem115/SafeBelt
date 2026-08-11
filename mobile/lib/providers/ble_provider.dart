import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/enums/ble_connection_state.dart';
import '../models/raw_ble_status.dart';
import '../services/ble/safebelt_ble_manager.dart';

final bleManagerProvider = Provider<SafebeltBleManager>((ref) {
  final manager = SafebeltBleManager();
  ref.onDispose(() => manager.dispose());
  return manager;
});

final bleConnectionStateProvider = StreamProvider<BleConnectionState>((ref) {
  final manager = ref.watch(bleManagerProvider);
  return manager.connectionStateStream;
});

final batteryLevelProvider = StreamProvider<int>((ref) {
  final manager = ref.watch(bleManagerProvider);
  return manager.batteryLevelStream;
});

final rawBleStatusProvider = StreamProvider<RawBleStatus>((ref) {
  final manager = ref.watch(bleManagerProvider);
  return manager.rawStatusStream;
});

final discoveredDevicesProvider = StreamProvider<List<DiscoveredDevice>>((ref) {
  final manager = ref.watch(bleManagerProvider);
  return manager.discoveredDevicesStream;
});

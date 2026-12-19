import 'dart:async';
import 'dart:convert';
import 'package:flutter_blue_plus/flutter_blue_plus.dart';
import 'package:permission_handler/permission_handler.dart';
import '../../core/constants/ble_constants.dart';
import '../../core/enums/ble_connection_state.dart';
import '../../models/emergency_event.dart';
import '../../models/raw_ble_status.dart';

class DiscoveredDevice {
  final BluetoothDevice device;
  final String name;
  final int rssi;

  DiscoveredDevice({
    required this.device,
    required this.name,
    required this.rssi,
  });
}

class SafebeltBleManager {
  BluetoothDevice? _connectedDevice;
  BluetoothCharacteristic? _alertCharacteristic;
  BluetoothCharacteristic? _ackCharacteristic;
  BluetoothCharacteristic? _statusCharacteristic;
  BluetoothCharacteristic? _batteryCharacteristic;

  StreamSubscription<List<ScanResult>>? _scanSubscription;
  StreamSubscription<BluetoothConnectionState>? _deviceStateSubscription;
  StreamSubscription<List<int>>? _alertSubscription;
  StreamSubscription<List<int>>? _statusSubscription;
  StreamSubscription<List<int>>? _batterySubscription;

  final _connectionStateController = StreamController<BleConnectionState>.broadcast();
  final _batteryLevelController = StreamController<int>.broadcast();
  final _rawStatusController = StreamController<RawBleStatus>.broadcast();
  final _emergencyEventController = StreamController<EmergencyEvent>.broadcast();
  final _discoveredDevicesController = StreamController<List<DiscoveredDevice>>.broadcast();

  BleConnectionState _currentState = BleConnectionState.disconnected;
  int _currentBattery = 0;
  RawBleStatus? _lastStatus;
  bool _manualDisconnect = false;
  final List<DiscoveredDevice> _discoveredDevices = [];

  Stream<BleConnectionState> get connectionStateStream => _connectionStateController.stream;
  Stream<int> get batteryLevelStream => _batteryLevelController.stream;
  Stream<RawBleStatus> get rawStatusStream => _rawStatusController.stream;
  Stream<EmergencyEvent> get emergencyEventStream => _emergencyEventController.stream;
  Stream<List<DiscoveredDevice>> get discoveredDevicesStream => _discoveredDevicesController.stream;

  BleConnectionState get currentState => _currentState;
  int get currentBattery => _currentBattery;
  RawBleStatus? get lastStatus => _lastStatus;
  BluetoothDevice? get connectedDevice => _connectedDevice;

  void _updateState(BleConnectionState newState) {
    _currentState = newState;
    _connectionStateController.add(newState);
  }

  Future<bool> checkAndRequestPermissions() async {
    final scanStatus = await Permission.bluetoothScan.request();
    final connectStatus = await Permission.bluetoothConnect.request();
    final locationStatus = await Permission.locationWhenInUse.request();

    // Android 12+ requires bluetoothScan and bluetoothConnect.
    // Android <= 11 requires location for Bluetooth LE scanning.
    final bleScanGranted = scanStatus.isGranted || locationStatus.isGranted;
    final bleConnectGranted = connectStatus.isGranted || locationStatus.isGranted;

    final allGranted = bleScanGranted && bleConnectGranted;
    if (!allGranted) {
      _updateState(BleConnectionState.permissionRequired);
    }
    return allGranted;
  }

  Future<bool> isBluetoothEnabled() async {
    final adapterState = await FlutterBluePlus.adapterState.first;
    if (adapterState != BluetoothAdapterState.on) {
      _updateState(BleConnectionState.bluetoothOff);
      return false;
    }
    return true;
  }

  Future<void> startScan({Duration timeout = const Duration(seconds: 10)}) async {
    if (!await isBluetoothEnabled()) return;
    if (!await checkAndRequestPermissions()) return;

    _discoveredDevices.clear();
    _discoveredDevicesController.add([]);

    await FlutterBluePlus.stopScan();

    // Check system bonded / already paired devices first
    try {
      final bonded = await FlutterBluePlus.bondedDevices;
      for (final device in bonded) {
        final name = device.platformName.trim();
        if (name.toLowerCase().contains('safebelt') || name.toLowerCase().contains('esp32')) {
          _discoveredDevices.add(DiscoveredDevice(
            device: device,
            name: name.isNotEmpty ? name : BleConstants.targetDeviceName,
            rssi: -50,
          ));
        }
      }
      if (_discoveredDevices.isNotEmpty) {
        _discoveredDevicesController.add(List.from(_discoveredDevices));
      }
    } catch (_) {
      // Ignore if not supported on this platform
    }

    _scanSubscription?.cancel();
    _scanSubscription = FlutterBluePlus.scanResults.listen((results) {
      for (final result in results) {
        final platformName = result.device.platformName.trim();
        final advName = result.advertisementData.advName.trim();
        final rawName = platformName.isNotEmpty ? platformName : advName;

        final isNameMatch = rawName.toLowerCase().contains('safebelt') ||
                            rawName.toLowerCase().contains('esp32');
        final isUuidMatch = result.advertisementData.serviceUuids.any(
          (u) => u.toString().toLowerCase().contains('7f4b0001') ||
                 u.toString().toLowerCase().contains('180f'),
        );

        if (isNameMatch || isUuidMatch) {
          final index = _discoveredDevices.indexWhere((d) => d.device.remoteId == result.device.remoteId);
          final discovered = DiscoveredDevice(
            device: result.device,
            name: rawName.isNotEmpty ? rawName : BleConstants.targetDeviceName,
            rssi: result.rssi,
          );

          if (index >= 0) {
            _discoveredDevices[index] = discovered;
          } else {
            _discoveredDevices.add(discovered);
          }
          _discoveredDevicesController.add(List.from(_discoveredDevices));
        }
      }
    });

    await FlutterBluePlus.startScan(
      timeout: timeout,
      androidScanMode: AndroidScanMode.lowLatency,
    );
  }

  Future<void> stopScan() async {
    await FlutterBluePlus.stopScan();
    _scanSubscription?.cancel();
  }

  Future<bool> connect(BluetoothDevice device) async {
    _manualDisconnect = false;
    _updateState(BleConnectionState.connecting);

    try {
      await stopScan();
      await device.connect(autoConnect: false, timeout: const Duration(seconds: 12));
      _connectedDevice = device;

      _deviceStateSubscription?.cancel();
      _deviceStateSubscription = device.connectionState.listen((state) {
        if (state == BluetoothConnectionState.disconnected) {
          _handleDisconnect();
        }
      });

      final discoveredServices = await device.discoverServices();
      final bool success = await _setupCharacteristics(discoveredServices);

      if (success) {
        _updateState(BleConnectionState.connected);
        return true;
      } else {
        await disconnect();
        return false;
      }
    } catch (e) {
      _updateState(BleConnectionState.disconnected);
      return false;
    }
  }

  Future<bool> _setupCharacteristics(List<BluetoothService> services) async {
    _alertCharacteristic = null;
    _ackCharacteristic = null;
    _statusCharacteristic = null;
    _batteryCharacteristic = null;

    for (final service in services) {
      final sUuid = service.uuid.toString().toLowerCase();
      if (sUuid == BleConstants.serviceUuid) {
        for (final char in service.characteristics) {
          final cUuid = char.uuid.toString().toLowerCase();
          if (cUuid == BleConstants.alertCharUuid) _alertCharacteristic = char;
          if (cUuid == BleConstants.ackCharUuid) _ackCharacteristic = char;
          if (cUuid == BleConstants.statusCharUuid) _statusCharacteristic = char;
        }
      } else if (sUuid == BleConstants.batteryServiceUuid) {
        for (final char in service.characteristics) {
          final cUuid = char.uuid.toString().toLowerCase();
          if (cUuid == BleConstants.batteryLevelCharUuid) _batteryCharacteristic = char;
        }
      }
    }

    if (_alertCharacteristic == null || _ackCharacteristic == null) {
      return false;
    }

    // Subscribe ALERT
    try {
      await _alertCharacteristic!.setNotifyValue(true);
      _alertSubscription?.cancel();
      _alertSubscription = _alertCharacteristic!.onValueReceived.listen((value) {
        final raw = utf8.decode(value, allowMalformed: true);
        final parsed = EmergencyEvent.tryParse(raw);
        if (parsed != null) {
          _emergencyEventController.add(parsed);
        }
      });
    } catch (_) {
      return false;
    }

    // Subscribe STATUS
    if (_statusCharacteristic != null) {
      try {
        await _statusCharacteristic!.setNotifyValue(true);
        _statusSubscription?.cancel();
        _statusSubscription = _statusCharacteristic!.onValueReceived.listen((value) {
          final raw = utf8.decode(value, allowMalformed: true).trim();
          _lastStatus = RawBleStatus(rawStatus: raw, receivedAt: DateTime.now());
          _rawStatusController.add(_lastStatus!);
        });
      } catch (_) {}
    }

    // Subscribe / Read BATTERY
    if (_batteryCharacteristic != null) {
      try {
        final val = await _batteryCharacteristic!.read();
        if (val.isNotEmpty) {
          _currentBattery = val.first;
          _batteryLevelController.add(_currentBattery);
        }
        await _batteryCharacteristic!.setNotifyValue(true);
        _batterySubscription?.cancel();
        _batterySubscription = _batteryCharacteristic!.onValueReceived.listen((value) {
          if (value.isNotEmpty) {
            _currentBattery = value.first;
            _batteryLevelController.add(_currentBattery);
          }
        });
      } catch (_) {}
    }

    return true;
  }

  Future<bool> writeAck(String ackString) async {
    if (_ackCharacteristic == null || _connectedDevice == null || _currentState != BleConnectionState.connected) {
      return false;
    }

    try {
      final bytes = utf8.encode(ackString);
      await _ackCharacteristic!.write(bytes, withoutResponse: false);
      return true;
    } catch (_) {
      return false;
    }
  }

  void _handleDisconnect() {
    _cleanupSubscriptions();
    _updateState(BleConnectionState.disconnected);

    if (!_manualDisconnect && _connectedDevice != null) {
      _scheduleAutoReconnect();
    }
  }

  void _scheduleAutoReconnect() async {
    if (_manualDisconnect || _connectedDevice == null) return;
    
    // Controlled backoff retry
    int attempts = 0;
    while (attempts < 5 && !_manualDisconnect && _currentState != BleConnectionState.connected) {
      attempts++;
      await Future.delayed(Duration(seconds: attempts * 3));
      if (_manualDisconnect || _currentState == BleConnectionState.connected) break;

      try {
        _updateState(BleConnectionState.connecting);
        await connect(_connectedDevice!);
        if (_currentState == BleConnectionState.connected) break;
      } catch (_) {}
    }
  }

  Future<void> disconnect() async {
    _manualDisconnect = true;
    _cleanupSubscriptions();
    if (_connectedDevice != null) {
      try {
        await _connectedDevice!.disconnect();
      } catch (_) {}
      _connectedDevice = null;
    }
    _updateState(BleConnectionState.disconnected);
  }

  void _cleanupSubscriptions() {
    _alertSubscription?.cancel();
    _statusSubscription?.cancel();
    _batterySubscription?.cancel();
    _deviceStateSubscription?.cancel();
    _scanSubscription?.cancel();
  }

  void dispose() {
    disconnect();
    _connectionStateController.close();
    _batteryLevelController.close();
    _rawStatusController.close();
    _emergencyEventController.close();
    _discoveredDevicesController.close();
  }
}

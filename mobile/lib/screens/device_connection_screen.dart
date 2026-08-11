import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/enums/ble_connection_state.dart';
import '../providers/ble_provider.dart';

class DeviceConnectionScreen extends ConsumerStatefulWidget {
  const DeviceConnectionScreen({super.key});

  @override
  ConsumerState<DeviceConnectionScreen> createState() => _DeviceConnectionScreenState();
}

class _DeviceConnectionScreenState extends ConsumerState<DeviceConnectionScreen> {
  bool _isScanning = false;

  void _startScanning() async {
    setState(() => _isScanning = true);
    final bleManager = ref.read(bleManagerProvider);
    await bleManager.startScan();
    Future.delayed(const Duration(seconds: 10), () {
      if (mounted) setState(() => _isScanning = false);
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final connectionStateAsync = ref.watch(bleConnectionStateProvider);
    final discoveredDevicesAsync = ref.watch(discoveredDevicesProvider);
    final bleManager = ref.read(bleManagerProvider);

    final connectionState = connectionStateAsync.value ?? bleManager.currentState;
    final discoveredDevices = discoveredDevicesAsync.value ?? [];

    return Scaffold(
      appBar: AppBar(
        title: const Text('Connect SafeBelt'),
      ),
      body: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Card(
              color: theme.colorScheme.surfaceContainerHighest,
              child: Padding(
                padding: const EdgeInsets.all(16.0),
                child: Row(
                  children: [
                    Icon(
                      connectionState == BleConnectionState.connected
                          ? Icons.bluetooth_connected
                          : Icons.bluetooth_searching,
                      color: connectionState == BleConnectionState.connected
                          ? Colors.green
                          : theme.colorScheme.primary,
                      size: 32,
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Status',
                            style: TextStyle(fontSize: 12, color: Colors.grey),
                          ),
                          Text(
                            connectionState.label,
                            style: theme.textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (connectionState == BleConnectionState.connected)
                      OutlinedButton(
                        onPressed: () => bleManager.disconnect(),
                        child: const Text('Disconnect'),
                      ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),
            ElevatedButton.icon(
              onPressed: _isScanning ? null : _startScanning,
              icon: _isScanning
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.search),
              label: Text(_isScanning ? 'Scanning...' : 'Scan for SafeBelt'),
            ),
            const SizedBox(height: 16),
            Text(
              'Discovered Devices',
              style: theme.textTheme.titleSmall?.copyWith(color: Colors.grey),
            ),
            const SizedBox(height: 8),
            Expanded(
              child: discoveredDevices.isEmpty
                  ? Center(
                      child: Text(
                        _isScanning ? 'Searching for SafeBelt_System...' : 'No SafeBelt devices found yet.',
                        style: const TextStyle(color: Colors.grey),
                      ),
                    )
                  : ListView.builder(
                      itemCount: discoveredDevices.length,
                      itemBuilder: (context, index) {
                        final deviceItem = discoveredDevices[index];
                        final isConnected = bleManager.connectedDevice?.remoteId == deviceItem.device.remoteId &&
                            connectionState == BleConnectionState.connected;

                        return Card(
                          child: ListTile(
                            leading: const Icon(Icons.watch),
                            title: Text(
                              deviceItem.name,
                              style: const TextStyle(fontWeight: FontWeight.bold),
                            ),
                            subtitle: Text('RSSI: ${deviceItem.rssi} dBm | ID: ${deviceItem.device.remoteId.str}'),
                            trailing: isConnected
                                ? const Chip(
                                    label: Text('Connected'),
                                    backgroundColor: Colors.greenAccent,
                                  )
                                : ElevatedButton(
                                    onPressed: () async {
                                      final messenger = ScaffoldMessenger.of(context);
                                      final success = await bleManager.connect(deviceItem.device);
                                      if (mounted) {
                                        messenger.showSnackBar(
                                          SnackBar(
                                            content: Text(success ? 'Connected to SafeBelt!' : 'Failed to connect.'),
                                          ),
                                        );
                                      }
                                    },
                                    child: const Text('Connect'),
                                  ),
                          ),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/enums/ble_connection_state.dart';
import '../core/enums/emergency_type.dart';
import '../providers/ble_provider.dart';
import '../providers/emergency_provider.dart';
import '../providers/settings_provider.dart';
import 'active_emergency_screen.dart';
import 'device_connection_screen.dart';
import 'event_history_screen.dart';
import 'settings_screen.dart';

class DashboardScreen extends ConsumerWidget {
  const DashboardScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final bleManager = ref.read(bleManagerProvider);
    final connectionStateAsync = ref.watch(bleConnectionStateProvider);
    final batteryAsync = ref.watch(batteryLevelProvider);
    final repository = ref.watch(emergencyRepositoryProvider);
    final settings = ref.watch(settingsProvider);

    final connectionState = connectionStateAsync.value ?? bleManager.currentState;
    final batteryPercent = batteryAsync.value ?? bleManager.currentBattery;

    // Automatically navigate to Active Emergency screen when an emergency is in progress
    ref.listen(activeEmergencyProvider, (previous, next) {
      if (next.value != null) {
        Navigator.of(context).push(
          MaterialPageRoute(
            builder: (_) => ActiveEmergencyScreen(progress: next.value!),
          ),
        );
      }
    });

    final isConnected = connectionState == BleConnectionState.connected;
    final history = repository.eventHistory;
    final lastEvent = history.isNotEmpty ? history.first : null;

    return Scaffold(
      appBar: AppBar(
        title: const Text('SafeBelt Dashboard'),
        actions: [
          IconButton(
            icon: const Icon(Icons.history),
            onPressed: () {
              Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => const EventHistoryScreen()),
              );
            },
          ),
          IconButton(
            icon: const Icon(Icons.settings),
            onPressed: () {
              Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => const SettingsScreen()),
              );
            },
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: () async {
          repository.retryPendingUploads();
        },
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            // Status Header Card
            Card(
              color: isConnected ? Colors.green.shade50 : Colors.red.shade50,
              elevation: 4,
              child: Padding(
                padding: const EdgeInsets.all(20.0),
                child: Column(
                  children: [
                    Icon(
                      isConnected ? Icons.check_circle_rounded : Icons.cancel_rounded,
                      size: 64,
                      color: isConnected ? Colors.green : Colors.red,
                    ),
                    const SizedBox(height: 12),
                    Text(
                      isConnected ? 'SafeBelt Connected' : 'SafeBelt Disconnected',
                      style: theme.textTheme.headlineSmall?.copyWith(
                        fontWeight: FontWeight.bold,
                        color: isConnected ? Colors.green.shade900 : Colors.red.shade900,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      isConnected
                          ? 'Active local fall and manual SOS monitoring active'
                          : 'Please pair and connect your SafeBelt device',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: isConnected ? Colors.green.shade800 : Colors.red.shade800,
                      ),
                    ),
                    const SizedBox(height: 16),
                    ElevatedButton.icon(
                      onPressed: () {
                        Navigator.of(context).push(
                          MaterialPageRoute(builder: (_) => const DeviceConnectionScreen()),
                        );
                      },
                      icon: Icon(isConnected ? Icons.bluetooth_connected : Icons.bluetooth_searching),
                      label: Text(isConnected ? 'Manage Connection' : 'Connect SafeBelt'),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),
            // Information Grid
            GridView.count(
              crossAxisCount: 2,
              crossAxisSpacing: 12,
              mainAxisSpacing: 12,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              children: [
                _buildInfoCard(
                  title: 'Device',
                  value: bleManager.connectedDevice?.platformName ?? 'SafeBelt_System',
                  subtitle: isConnected ? 'Paired' : 'Not Connected',
                  icon: Icons.watch,
                  color: Colors.blue,
                ),
                _buildInfoCard(
                  title: 'Battery',
                  value: '$batteryPercent%',
                  subtitle: _getBatteryStatus(batteryPercent),
                  icon: Icons.battery_charging_full,
                  color: _getBatteryColor(batteryPercent),
                ),
                _buildInfoCard(
                  title: 'Bluetooth',
                  value: connectionState.label,
                  subtitle: 'BLE 4.2/5.0',
                  icon: Icons.bluetooth,
                  color: Colors.indigo,
                ),
                _buildInfoCard(
                  title: 'Emergency Service',
                  value: 'Ready',
                  subtitle: 'Server: ${settings.baseUrl}',
                  icon: Icons.cloud_done,
                  color: Colors.teal,
                ),
              ],
            ),
            const SizedBox(height: 16),
            // Last Event Summary Card
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16.0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          'Last Event',
                          style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
                        ),
                        if (lastEvent != null)
                          TextButton(
                            onPressed: () {
                              Navigator.of(context).push(
                                MaterialPageRoute(builder: (_) => const EventHistoryScreen()),
                              );
                            },
                            child: const Text('View All'),
                          ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    if (lastEvent == null)
                      const Padding(
                        padding: EdgeInsets.symmetric(vertical: 12.0),
                        child: Text(
                          'No emergency events recorded.',
                          style: TextStyle(color: Colors.grey),
                        ),
                      )
                    else
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: Icon(
                          lastEvent.event.type == EmergencyType.fall ? Icons.warning : Icons.sos,
                          color: lastEvent.event.type == EmergencyType.fall ? Colors.red : Colors.orange,
                          size: 36,
                        ),
                        title: Text(
                          lastEvent.event.type.label,
                          style: const TextStyle(fontWeight: FontWeight.bold),
                        ),
                        subtitle: Text(
                          'ID: ${lastEvent.event.eventId} | Battery: ${lastEvent.event.batteryPercentage}%\nTime: ${lastEvent.event.receivedAt.toLocal().toString().split('.').first}',
                        ),
                        trailing: Chip(
                          label: Text(lastEvent.state, style: const TextStyle(fontSize: 10)),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildInfoCard({
    required String title,
    required String value,
    required String subtitle,
    required IconData icon,
    required Color color,
  }) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(title, style: const TextStyle(fontSize: 12, color: Colors.grey)),
                Icon(icon, color: color, size: 20),
              ],
            ),
            Text(
              value,
              style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
            ),
            Text(
              subtitle,
              style: TextStyle(fontSize: 11, color: color),
            ),
          ],
        ),
      ),
    );
  }

  String _getBatteryStatus(int percent) {
    if (percent > 80) return 'Good';
    if (percent > 40) return 'Normal';
    if (percent > 15) return 'Low';
    return 'Critical';
  }

  Color _getBatteryColor(int percent) {
    if (percent > 40) return Colors.green;
    if (percent > 15) return Colors.orange;
    return Colors.red;
  }
}

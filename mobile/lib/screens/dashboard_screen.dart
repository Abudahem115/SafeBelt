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

  void _showSettingsPinDialog(BuildContext context) {
    final controller = TextEditingController();
    showDialog(
      context: context,
      builder: (ctx) {
        return AlertDialog(
          title: Row(
            children: const [
              Icon(Icons.lock, color: Colors.indigo),
              SizedBox(width: 8),
              Text('การยืนยันความปลอดภัย'),
            ],
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('กรุณากรอกรหัส PIN 4 หลักเพื่อเข้าสู่การตั้งค่า:'),
              const SizedBox(height: 12),
              TextField(
                controller: controller,
                keyboardType: TextInputType.number,
                obscureText: true,
                maxLength: 4,
                autofocus: true,
                decoration: const InputDecoration(
                  labelText: 'รหัส PIN',
                  border: OutlineInputBorder(),
                  prefixIcon: Icon(Icons.pin),
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('ยกเลิก'),
            ),
            ElevatedButton(
              onPressed: () {
                if (controller.text.trim() == '2580') {
                  Navigator.of(ctx).pop();
                  Navigator.of(context).push(
                    MaterialPageRoute(builder: (_) => const SettingsScreen()),
                  );
                } else {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text('รหัส PIN ไม่ถูกต้อง! ปฏิเสธการเข้าถึง'),
                      backgroundColor: Colors.red,
                      duration: Duration(seconds: 2),
                    ),
                  );
                  Navigator.of(ctx).pop();
                }
              },
              child: const Text('ปลดล็อก'),
            ),
          ],
        );
      },
    );
  }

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

    // Automatically navigate to Active Emergency screen ONLY ONCE when an emergency starts
    ref.listen(activeEmergencyProvider, (previous, next) {
      if (previous?.value == null && next.value != null) {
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

    String serverDisplay = settings.baseUrl;
    if (serverDisplay.contains('supabase.co')) {
      serverDisplay = 'Supabase Cloud (HTTPS)';
    } else if (serverDisplay.contains('192.168.') || serverDisplay.contains('10.0.2.')) {
      serverDisplay = 'เซิร์ฟเวอร์ PC ท้องถิ่น';
    }

    return Scaffold(
      appBar: AppBar(
        title: const Text('SafeBelt แดชบอร์ด'),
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
            onPressed: () => _showSettingsPinDialog(context),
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
                      isConnected ? 'เชื่อมต่อ SafeBelt แล้ว' : 'ไม่ได้เชื่อมต่อ SafeBelt',
                      style: theme.textTheme.headlineSmall?.copyWith(
                        fontWeight: FontWeight.bold,
                        color: isConnected ? Colors.green.shade900 : Colors.red.shade900,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      isConnected
                          ? 'ระบบตรวจจับการหกล้มและขอความช่วยเหลือ SOS พร้อมทำงาน'
                          : 'กรุณาจับคู่และเชื่อมต่อกับอุปกรณ์ SafeBelt',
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
                      label: Text(isConnected ? 'จัดการการเชื่อมต่อ' : 'เชื่อมต่อ SafeBelt'),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),
            // Information Grid with updated icons, ratio, and layout
            GridView.count(
              crossAxisCount: 2,
              crossAxisSpacing: 12,
              mainAxisSpacing: 12,
              childAspectRatio: 1.1,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              children: [
                _buildInfoCard(
                  title: 'อุปกรณ์',
                  value: bleManager.connectedDevice?.platformName ?? 'SafeBelt_System',
                  subtitle: isConnected ? 'จับคู่แล้ว' : 'ไม่ได้เชื่อมต่อ',
                  icon: Icons.security,
                  color: Colors.blue,
                ),
                _buildInfoCard(
                  title: 'แบตเตอรี่',
                  value: '$batteryPercent%',
                  subtitle: _getBatteryStatus(batteryPercent),
                  icon: Icons.battery_charging_full,
                  color: _getBatteryColor(batteryPercent),
                ),
                _buildInfoCard(
                  title: 'บลูทูธ',
                  value: connectionState.label,
                  subtitle: 'BLE 4.2/5.0',
                  icon: Icons.bluetooth,
                  color: Colors.indigo,
                ),
                _buildInfoCard(
                  title: 'บริการฉุกเฉิน',
                  value: 'พร้อมทำงาน',
                  subtitle: serverDisplay,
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
                          'เหตุการณ์ล่าสุด',
                          style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
                        ),
                        if (lastEvent != null)
                          TextButton(
                            onPressed: () {
                              Navigator.of(context).push(
                                MaterialPageRoute(builder: (_) => const EventHistoryScreen()),
                              );
                            },
                            child: const Text('ดูทั้งหมด'),
                          ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    if (lastEvent == null)
                      const Padding(
                        padding: EdgeInsets.symmetric(vertical: 12.0),
                        child: Text(
                          'ยังไม่มีประวัติเหตุการณ์ฉุกเฉิน',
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
                          'รหัส: ${lastEvent.event.eventId} | แบตเตอรี่: ${lastEvent.event.batteryPercentage}%\nเวลา: ${lastEvent.event.receivedAt.toLocal().toString().split('.').first}',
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
        padding: const EdgeInsets.all(14.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 11, color: Colors.grey),
                  ),
                ),
                Icon(icon, color: color, size: 20),
              ],
            ),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(
                value,
                style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
              ),
            ),
            Text(
              subtitle,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 10, color: color),
            ),
          ],
        ),
      ),
    );
  }

  String _getBatteryStatus(int percent) {
    if (percent > 80) return 'ดีมาก';
    if (percent > 40) return 'ปกติ';
    if (percent > 15) return 'ต่ำ';
    return 'วิกฤต';
  }

  Color _getBatteryColor(int percent) {
    if (percent > 40) return Colors.green;
    if (percent > 15) return Colors.orange;
    return Colors.red;
  }
}

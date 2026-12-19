import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:permission_handler/permission_handler.dart';
import '../providers/ble_provider.dart';
import '../providers/emergency_provider.dart';
import 'dashboard_screen.dart';

class OnboardingScreen extends ConsumerStatefulWidget {
  const OnboardingScreen({super.key});

  @override
  ConsumerState<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends ConsumerState<OnboardingScreen> {
  bool _btGranted = false;
  bool _locGranted = false;

  @override
  void initState() {
    super.initState();
    _checkPermissions();
  }

  Future<void> _checkPermissions() async {
    final bt = await Permission.bluetoothScan.isGranted && await Permission.bluetoothConnect.isGranted;
    final loc = await Permission.locationWhenInUse.isGranted;
    setState(() {
      _btGranted = bt;
      _locGranted = loc;
    });
  }

  Future<void> _requestPermissions() async {
    final bleManager = ref.read(bleManagerProvider);
    final locationService = ref.read(locationServiceProvider);
    await bleManager.checkAndRequestPermissions();
    await locationService.requestLocationPermission();
    await _checkPermissions();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Spacer(),
              Center(
                child: Container(
                  padding: const EdgeInsets.all(24),
                  decoration: BoxDecoration(
                    color: theme.colorScheme.primaryContainer,
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    Icons.health_and_safety_rounded,
                    size: 80,
                    color: theme.colorScheme.primary,
                  ),
                ),
              ),
              const SizedBox(height: 32),
              Text(
                'SafeBelt',
                textAlign: TextAlign.center,
                style: theme.textTheme.headlineLarge?.copyWith(
                  fontWeight: FontWeight.bold,
                  color: theme.colorScheme.primary,
                ),
              ),
              const SizedBox(height: 16),
              Text(
                'ระบบสายรัดเอวแจ้งเตือนฉุกเฉินอัตโนมัติ SafeBelt เชื่อมต่อกับอุปกรณ์และส่งสัญญาณขอความช่วยเหลือพร้อมพิกัดตำแหน่งไปยังผู้ดูแลทาง LINE ทันที',
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyLarge?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                  height: 1.5,
                ),
              ),
              const Spacer(),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16.0),
                  child: Column(
                    children: [
                      ListTile(
                        leading: Icon(
                          _btGranted ? Icons.check_circle : Icons.bluetooth,
                          color: _btGranted ? Colors.green : theme.colorScheme.primary,
                        ),
                        title: const Text('สิทธิ์การใช้งานบลูทูธ'),
                        subtitle: const Text('จำเป็นสำหรับการเชื่อมต่อกับอุปกรณ์ SafeBelt'),
                        trailing: _btGranted
                            ? null
                            : TextButton(
                                onPressed: _requestPermissions,
                                child: const Text('อนุญาต'),
                              ),
                      ),
                      const Divider(),
                      ListTile(
                        leading: Icon(
                          _locGranted ? Icons.check_circle : Icons.location_on,
                          color: _locGranted ? Colors.green : theme.colorScheme.primary,
                        ),
                        title: const Text('สิทธิ์การใช้งานตำแหน่ง GPS'),
                        subtitle: const Text('จำเป็นสำหรับการส่งพิกัดฉุกเฉินไปยังผู้ดูแล'),
                        trailing: _locGranted
                            ? null
                            : TextButton(
                                onPressed: _requestPermissions,
                                child: const Text('อนุญาต'),
                              ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 24),
              ElevatedButton(
                onPressed: () {
                  Navigator.of(context).pushReplacement(
                    MaterialPageRoute(builder: (_) => const DashboardScreen()),
                  );
                },
                child: const Text('เริ่มต้นใช้งาน'),
              ),
              const SizedBox(height: 16),
            ],
          ),
        ),
      ),
    );
  }
}

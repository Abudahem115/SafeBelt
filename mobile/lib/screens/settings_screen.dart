import 'dart:math';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/config/app_environment.dart';
import '../core/constants/api_constants.dart';
import '../models/emergency_event.dart';
import '../providers/emergency_provider.dart';
import '../providers/settings_provider.dart';

class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key});

  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen> {
  late TextEditingController _urlController;
  late TextEditingController _tokenController;
  late TextEditingController _deviceIdController;

  @override
  void initState() {
    super.initState();
    final settings = ref.read(settingsProvider);
    _urlController = TextEditingController(
      text: settings.baseUrl.isNotEmpty ? settings.baseUrl : AppEnvironment.productionBaseUrl,
    );
    _tokenController = TextEditingController(
      text: settings.authToken.isNotEmpty ? settings.authToken : ApiConstants.defaultAuthToken,
    );
    _deviceIdController = TextEditingController(
      text: settings.deviceId.isNotEmpty ? settings.deviceId : ApiConstants.defaultDeviceId,
    );
  }

  @override
  void dispose() {
    _urlController.dispose();
    _tokenController.dispose();
    _deviceIdController.dispose();
    super.dispose();
  }

  String _generateRandomHexId() {
    final rand = Random().nextInt(0xFFFFFFFF);
    return rand.toRadixString(16).padLeft(8, '0').toUpperCase();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final settings = ref.watch(settingsProvider);
    final settingsNotifier = ref.read(settingsProvider.notifier);
    final repository = ref.watch(emergencyRepositoryProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('การตั้งค่า'),
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          // Auto-configured cloud status banner
          Card(
            color: const Color(0xFFF0FDF4),
            elevation: 1,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
              side: const BorderSide(color: Color(0xFF86EFAC)),
            ),
            child: const Padding(
              padding: EdgeInsets.all(16),
              child: Row(
                children: [
                  Icon(Icons.cloud_done, color: Color(0xFF16A34A), size: 32),
                  SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'ระบบเชื่อมต่อคลาวด์อัตโนมัติ',
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            color: Color(0xFF14532D),
                            fontSize: 15,
                          ),
                        ),
                        SizedBox(height: 3),
                        Text(
                          'เซิร์ฟเวอร์และโทเค็น API ถูกกำหนดค่าอัตโนมัติแล้ว พร้อมใช้งานทันที',
                          style: TextStyle(
                            color: Color(0xFF166534),
                            fontSize: 12,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          Text('การกำหนดค่าสภาพแวดล้อมและเซิร์ฟเวอร์', style: theme.textTheme.titleMedium),
          const SizedBox(height: 4),
          Text(
            kReleaseMode
                ? 'โหมด: RELEASE (ระบบสำหรับใช้งานจริง กำหนดค่าอัตโนมัติ)'
                : 'โหมด: DEBUG (สามารถปรับแต่งสำหรับการพัฒนาทดสอบได้)',
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.bold,
              color: kReleaseMode ? Colors.green : Colors.amber.shade900,
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _urlController,
            enabled: !kReleaseMode,
            decoration: InputDecoration(
              labelText: 'URL หลักของเซิร์ฟเวอร์',
              border: const OutlineInputBorder(),
              hintText: 'https://your-project-ref.supabase.co/functions/v1',
              helperText: kReleaseMode ? 'เชื่อมต่อกับ Supabase Cloud อัตโนมัติ' : null,
              prefixIcon: const Icon(Icons.cloud_outlined),
            ),
            onChanged: (val) => settingsNotifier.setBaseUrl(val.trim()),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _deviceIdController,
            decoration: const InputDecoration(
              labelText: 'รหัสอุปกรณ์ SafeBelt',
              border: OutlineInputBorder(),
              helperText: 'กำหนดรหัสอุปกรณ์เริ่มต้นอัตโนมัติ (SB-001)',
              prefixIcon: Icon(Icons.perm_identity),
            ),
            onChanged: (val) => settingsNotifier.setDeviceId(val.trim()),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _tokenController,
            decoration: InputDecoration(
              labelText: 'โทเค็นสิทธิ์ API (Bearer Token)',
              border: const OutlineInputBorder(),
              helperText: 'กำหนดค่าความปลอดภัยอัตโนมัติเรียบร้อยแล้ว',
              prefixIcon: const Icon(Icons.lock_outline),
            ),
            obscureText: true,
            onChanged: (val) => settingsNotifier.setAuthToken(val.trim()),
          ),
          const Divider(height: 32),
          SwitchListTile(
            title: const Text('โหมดนักพัฒนา / การวินิจฉัย'),
            subtitle: const Text('เปิดใช้งานการจำลองเหตุการณ์ฉุกเฉินและบันทึกระบบ'),
            value: settings.isDeveloperMode,
            onChanged: (val) => settingsNotifier.toggleDeveloperMode(val),
          ),
          if (settings.isDeveloperMode) ...[
            const SizedBox(height: 16),
            Card(
              color: const Color(0xFFFFFBEB), // High contrast warm yellow card
              elevation: 3,
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: const [
                        Icon(Icons.bug_report, color: Color(0xFFB45309)),
                        SizedBox(width: 8),
                        Text(
                          'แผงทดสอบสำหรับนักพัฒนา',
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            color: Color(0xFFB45309),
                            fontSize: 16,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    const Text(
                      'กดปุ่มด้านล่างเพื่อจำลองแพ็กเก็ต BLE ฉุกเฉินแบบสุ่ม Event ID ใหม่ ส่งตรงไปยังสุ่ม LINE ผู้ดูแล:',
                      style: TextStyle(
                        color: Colors.black87, // High contrast readable text
                        fontSize: 13,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    const SizedBox(height: 16),
                    ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.red.shade600,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 12),
                      ),
                      onPressed: () {
                        final hexId = _generateRandomHexId();
                        final simulated = EmergencyEvent.tryParse('E,$hexId,1,85');
                        if (simulated != null) {
                          repository.processEmergency(simulated);
                        }
                      },
                      icon: const Icon(Icons.warning, color: Colors.white),
                      label: const Text(
                        'จำลองการหกล้ม (Fall Emergency)',
                        style: TextStyle(fontWeight: FontWeight.bold, color: Colors.white),
                      ),
                    ),
                    const SizedBox(height: 10),
                    ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.orange.shade800,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 12),
                      ),
                      onPressed: () {
                        final hexId = _generateRandomHexId();
                        final simulated = EmergencyEvent.tryParse('E,$hexId,2,90');
                        if (simulated != null) {
                          repository.processEmergency(simulated);
                        }
                      },
                      icon: const Icon(Icons.sos, color: Colors.white),
                      label: const Text(
                        'จำลองการกด SOS (Manual SOS)',
                        style: TextStyle(fontWeight: FontWeight.bold, color: Colors.white),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
          const SizedBox(height: 24),
          Center(
            child: Text(
              'SafeBelt Mobile v1.0.0',
              style: TextStyle(color: Colors.grey.shade600),
            ),
          ),
        ],
      ),
    );
  }
}

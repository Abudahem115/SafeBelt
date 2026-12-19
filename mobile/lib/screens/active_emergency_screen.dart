import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/enums/emergency_state.dart';
import '../core/enums/emergency_type.dart';
import '../providers/emergency_provider.dart';
import '../repositories/emergency_repository.dart';

class ActiveEmergencyScreen extends ConsumerWidget {
  final ActiveEmergencyProgress progress;

  const ActiveEmergencyScreen({
    super.key,
    required this.progress,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final isFall = progress.event.type == EmergencyType.fall;
    final state = progress.state;

    return Scaffold(
      appBar: AppBar(
        title: const Text('กำลังดำเนินการฉุกเฉิน'),
        backgroundColor: theme.colorScheme.error,
        foregroundColor: theme.colorScheme.onError,
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(24.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: theme.colorScheme.errorContainer,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: theme.colorScheme.error, width: 2),
              ),
              child: Column(
                children: [
                  Icon(
                    isFall ? Icons.warning_amber_rounded : Icons.sos_rounded,
                    size: 64,
                    color: theme.colorScheme.onErrorContainer,
                  ),
                  const SizedBox(height: 12),
                  Text(
                    isFall ? 'ตรวจพบการหกล้ม!' : 'เปิดใช้งาน SOS ด่วน!',
                    textAlign: TextAlign.center,
                    style: theme.textTheme.headlineMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                      color: theme.colorScheme.onErrorContainer,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 24),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16.0),
                child: Column(
                  children: [
                    _buildDetailRow('รหัสเหตุการณ์', progress.event.eventId),
                    const Divider(),
                    _buildDetailRow('แบตเตอรี่', '${progress.event.batteryPercentage}%'),
                    const Divider(),
                    _buildDetailRow(
                      'เวลาเกิดเหตุ',
                      progress.event.receivedAt.toLocal().toString().split('.').first,
                    ),
                    const Divider(),
                    _buildDetailRow(
                      'สถานะ GPS',
                      progress.location.available
                          ? 'พิกัดพร้อมใช้งาน (${progress.location.source})'
                          : 'ไม่พบพิกัด (กำลังส่งโดยไม่มี GPS)',
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 24),
            Text(
              'สถานะการส่งข้อมูล',
              style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 12),
            _buildStatusTile(
              title: '1. รับสัญญาณฉุกเฉิน BLE',
              subtitle: 'วิเคราะห์ข้อมูลเหตุการณ์ ${progress.event.eventId} สำเร็จ',
              isComplete: true,
              isCurrent: state == EmergencyState.received,
            ),
            _buildStatusTile(
              title: '2. รับพิกัดตำแหน่ง GPS',
              subtitle: progress.location.available
                  ? 'ได้รับพิกัดตำแหน่งแม่นยำแล้ว'
                  : 'กำลังดึงพิกัดตำแหน่ง GPS...',
              isComplete: progress.location.available || state.index > EmergencyState.locationAcquiring.index,
              isCurrent: state == EmergencyState.locationAcquiring,
            ),
            _buildStatusTile(
              title: '3. อัปโหลดไปยังเซิร์ฟเวอร์',
              subtitle: state.index >= EmergencyState.backendAccepted.index
                  ? 'เซิร์ฟเวอร์ SafeBelt ตอบรับข้อมูลแล้ว'
                  : (state == EmergencyState.waitingNetwork ? 'กำลังรอการเชื่อมต่ออินเทอร์เน็ต' : 'กำลังอัปโหลดไปยังเซิร์ฟเวอร์...'),
              isComplete: state.index >= EmergencyState.backendAccepted.index,
              isCurrent: state == EmergencyState.uploading || state == EmergencyState.waitingNetwork,
            ),
            _buildStatusTile(
              title: '4. แจ้งเตือนผู้ดูแลผ่าน LINE',
              subtitle: state.index >= EmergencyState.backendAccepted.index
                  ? 'ส่งการแจ้งเตือนไปยังผู้ดูแลทาง LINE แล้ว'
                  : 'กำลังรอการยืนยันจากเซิร์ฟเวอร์',
              isComplete: state.index >= EmergencyState.backendAccepted.index,
              isCurrent: state == EmergencyState.backendAccepted,
            ),
            _buildStatusTile(
              title: '5. สัญญาณตอบรับ ACK อุปกรณ์',
              subtitle: state == EmergencyState.acked
                  ? 'ส่งสัญญาณ ACK ไปยัง ESP32 เรียบร้อย'
                  : 'กำลังรอการยืนยันจากเซิร์ฟเวอร์ก่อนส่ง ACK',
              isComplete: state == EmergencyState.acked,
              isCurrent: state == EmergencyState.waitingBleAck,
            ),
            const SizedBox(height: 24),
            if (state == EmergencyState.waitingNetwork || state == EmergencyState.failed)
              ElevatedButton.icon(
                style: ElevatedButton.styleFrom(backgroundColor: theme.colorScheme.error),
                onPressed: () {
                  final repository = ref.read(emergencyRepositoryProvider);
                  repository.uploadEmergency(progress);
                },
                icon: const Icon(Icons.refresh),
                label: const Text('ลองอัปโหลดอีกครั้ง'),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildDetailRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4.0),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: const TextStyle(color: Colors.grey)),
          Text(value, style: const TextStyle(fontWeight: FontWeight.bold)),
        ],
      ),
    );
  }

  Widget _buildStatusTile({
    required String title,
    required String subtitle,
    required bool isComplete,
    required bool isCurrent,
  }) {
    return Card(
      color: isComplete ? Colors.green.shade50 : (isCurrent ? Colors.amber.shade50 : null),
      child: ListTile(
        leading: isComplete
            ? const Icon(Icons.check_circle, color: Colors.green)
            : (isCurrent
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.radio_button_unchecked, color: Colors.grey)),
        title: Text(
          title,
          style: TextStyle(
            fontWeight: isCurrent || isComplete ? FontWeight.bold : FontWeight.normal,
          ),
        ),
        subtitle: Text(subtitle),
      ),
    );
  }
}

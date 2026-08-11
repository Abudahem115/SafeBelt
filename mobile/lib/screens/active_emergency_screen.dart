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
        title: const Text('Active Emergency'),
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
                    isFall ? 'FALL DETECTED' : 'MANUAL SOS ACTIVATED',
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
                    _buildDetailRow('Event ID', progress.event.eventId),
                    const Divider(),
                    _buildDetailRow('Battery', '${progress.event.batteryPercentage}%'),
                    const Divider(),
                    _buildDetailRow(
                      'Time',
                      progress.event.receivedAt.toLocal().toString().split('.').first,
                    ),
                    const Divider(),
                    _buildDetailRow(
                      'GPS Source',
                      progress.location.available
                          ? 'Available (${progress.location.source})'
                          : 'Unavailable (Dispatching without GPS)',
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 24),
            Text(
              'Delivery Status',
              style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 12),
            _buildStatusTile(
              title: '1. BLE Emergency Received',
              subtitle: 'Event ${progress.event.eventId} parsed safely',
              isComplete: true,
              isCurrent: state == EmergencyState.received,
            ),
            _buildStatusTile(
              title: '2. GPS Location Acquisition',
              subtitle: progress.location.available
                  ? 'Accurate location acquired'
                  : 'Acquiring GPS location...',
              isComplete: progress.location.available || state.index > EmergencyState.locationAcquiring.index,
              isCurrent: state == EmergencyState.locationAcquiring,
            ),
            _buildStatusTile(
              title: '3. Backend API Upload',
              subtitle: state.index >= EmergencyState.backendAccepted.index
                  ? 'Accepted by SafeBelt Server'
                  : (state == EmergencyState.waitingNetwork ? 'Waiting for internet connection' : 'Uploading to backend...'),
              isComplete: state.index >= EmergencyState.backendAccepted.index,
              isCurrent: state == EmergencyState.uploading || state == EmergencyState.waitingNetwork,
            ),
            _buildStatusTile(
              title: '4. LINE Caregiver Notification',
              subtitle: state.index >= EmergencyState.backendAccepted.index
                  ? 'Pushed to LINE Group/Caregivers'
                  : 'Pending backend confirmation',
              isComplete: state.index >= EmergencyState.backendAccepted.index,
              isCurrent: state == EmergencyState.backendAccepted,
            ),
            _buildStatusTile(
              title: '5. SafeBelt Hardware ACK',
              subtitle: state == EmergencyState.acked
                  ? 'ACK sent to ESP32'
                  : 'Waiting for backend confirmation before ACK',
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
                label: const Text('Retry Network Upload'),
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

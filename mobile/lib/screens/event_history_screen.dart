import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/enums/emergency_type.dart';
import '../providers/emergency_provider.dart';

class EventHistoryScreen extends ConsumerWidget {
  const EventHistoryScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final repository = ref.watch(emergencyRepositoryProvider);
    final history = repository.eventHistory;

    return Scaffold(
      appBar: AppBar(
        title: const Text('ประวัติเหตุการณ์ฉุกเฉิน'),
      ),
      body: history.isEmpty
          ? const Center(
              child: Text(
                'ไม่มีประวัติเหตุการณ์ฉุกเฉิน',
                style: TextStyle(color: Colors.grey),
              ),
            )
          : ListView.builder(
              padding: const EdgeInsets.all(16),
              itemCount: history.length,
              itemBuilder: (context, index) {
                final item = history[index];
                final isFall = item.event.type == EmergencyType.fall;

                return Card(
                  child: ListTile(
                    leading: CircleAvatar(
                      backgroundColor: isFall ? Colors.red.shade100 : Colors.orange.shade100,
                      child: Icon(
                        isFall ? Icons.warning_amber : Icons.sos,
                        color: isFall ? Colors.red : Colors.orange,
                      ),
                    ),
                    title: Text(
                      '${item.event.type.label} (${item.event.eventId})',
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),
                    subtitle: Text(
                      'เวลา: ${item.event.receivedAt.toLocal().toString().split('.').first}\nแบตเตอรี่: ${item.event.batteryPercentage}%',
                    ),
                    trailing: Chip(
                      label: Text(
                        item.state,
                        style: const TextStyle(fontSize: 10),
                      ),
                      backgroundColor: item.state == 'acked' ? Colors.green.shade100 : Colors.amber.shade100,
                    ),
                  ),
                );
              },
            ),
    );
  }
}

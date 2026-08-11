import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/config/app_environment.dart';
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
    _urlController = TextEditingController(text: settings.baseUrl);
    _tokenController = TextEditingController(text: settings.authToken);
    _deviceIdController = TextEditingController(text: settings.deviceId);
  }

  @override
  void dispose() {
    _urlController.dispose();
    _tokenController.dispose();
    _deviceIdController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final settings = ref.watch(settingsProvider);
    final settingsNotifier = ref.read(settingsProvider.notifier);
    final repository = ref.watch(emergencyRepositoryProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Settings'),
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text('Environment & Backend Configuration', style: theme.textTheme.titleMedium),
          const SizedBox(height: 4),
          Text(
            kReleaseMode
                ? 'Mode: RELEASE (Production HTTPS Enforced)'
                : 'Mode: DEBUG (Configurable for Development & Production)',
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.bold,
              color: kReleaseMode ? Colors.green : Colors.amber.shade900,
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _urlController,
            decoration: const InputDecoration(
              labelText: 'Backend Base URL',
              border: OutlineInputBorder(),
              hintText: 'https://safebelt-production.up.railway.app',
            ),
            onChanged: (val) => settingsNotifier.setBaseUrl(val.trim()),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              OutlinedButton.icon(
                icon: const Icon(Icons.cloud, size: 16),
                label: const Text('Production HTTPS'),
                onPressed: () {
                  _urlController.text = AppEnvironment.productionBaseUrl;
                  settingsNotifier.setBaseUrl(AppEnvironment.productionBaseUrl);
                },
              ),
              const SizedBox(width: 8),
              if (!kReleaseMode)
                OutlinedButton.icon(
                  icon: const Icon(Icons.computer, size: 16),
                  label: const Text('Local PC (http)'),
                  onPressed: () {
                    _urlController.text = AppEnvironment.developmentBaseUrl;
                    settingsNotifier.setBaseUrl(AppEnvironment.developmentBaseUrl);
                  },
                ),
            ],
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _deviceIdController,
            decoration: const InputDecoration(
              labelText: 'SafeBelt Device ID',
              border: OutlineInputBorder(),
            ),
            onChanged: (val) => settingsNotifier.setDeviceId(val.trim()),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _tokenController,
            decoration: const InputDecoration(
              labelText: 'API Authorization Bearer Token',
              border: OutlineInputBorder(),
            ),
            obscureText: true,
            onChanged: (val) => settingsNotifier.setAuthToken(val.trim()),
          ),
          const Divider(height: 32),
          Text('Localization & Language', style: theme.textTheme.titleMedium),
          const SizedBox(height: 8),
          SegmentedButton<String>(
            segments: const [
              ButtonSegment(value: 'en', label: Text('English')),
              ButtonSegment(value: 'ar', label: Text('العربية')),
              ButtonSegment(value: 'th', label: Text('ไทย')),
            ],
            selected: {settings.locale.languageCode},
            onSelectionChanged: (set) {
              if (set.isNotEmpty) {
                settingsNotifier.setLanguage(set.first);
              }
            },
          ),
          const Divider(height: 32),
          SwitchListTile(
            title: const Text('Developer / Diagnostics Mode'),
            subtitle: const Text('Enable emergency simulation and diagnostic logging'),
            value: settings.isDeveloperMode,
            onChanged: (val) => settingsNotifier.toggleDeveloperMode(val),
          ),
          if (settings.isDeveloperMode) ...[
            const SizedBox(height: 16),
            Card(
              color: Colors.amber.shade50,
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: const [
                        Icon(Icons.bug_report, color: Colors.amber),
                        SizedBox(width: 8),
                        Text(
                          'DEVELOPER SIMULATION PANEL',
                          style: TextStyle(fontWeight: FontWeight.bold, color: Colors.amber),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    const Text('Simulate ESP32 BLE Alert Packets for UI/API verification:'),
                    const SizedBox(height: 12),
                    ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
                      onPressed: () {
                        final simulated = EmergencyEvent.tryParse('E,000000AA,1,80');
                        if (simulated != null) {
                          repository.processEmergency(simulated);
                        }
                      },
                      icon: const Icon(Icons.warning),
                      label: const Text('Simulate Fall (E,000000AA,1,80)'),
                    ),
                    const SizedBox(height: 8),
                    ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(backgroundColor: Colors.orange),
                      onPressed: () {
                        final simulated = EmergencyEvent.tryParse('E,000000AB,2,80');
                        if (simulated != null) {
                          repository.processEmergency(simulated);
                        }
                      },
                      icon: const Icon(Icons.sos),
                      label: const Text('Simulate Manual SOS (E,000000AB,2,80)'),
                    ),
                  ],
                ),
              ),
            ),
          ],
          const SizedBox(height: 24),
          Center(
            child: Text(
              'SafeBelt Mobile v1.0.0+1',
              style: TextStyle(color: Colors.grey.shade600),
            ),
          ),
        ],
      ),
    );
  }
}

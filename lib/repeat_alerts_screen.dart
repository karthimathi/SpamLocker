import 'package:flutter/material.dart';
import 'native.dart';

class RepeatAlertsScreen extends StatefulWidget {
  const RepeatAlertsScreen({super.key});

  @override
  State<RepeatAlertsScreen> createState() => _RepeatAlertsScreenState();
}

class _RepeatAlertsScreenState extends State<RepeatAlertsScreen> {
  bool loading = true;
  bool saving = false;
  bool enabled = true;
  bool excludeTrusted = true;
  bool notificationsEnabled = false;
  int threshold = 5;
  int windowMinutes = 10;
  List<String> history = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final settings = await Native.getRepeatAlertSettings();
    final log = await Native.getRepeatAlertLog();
    final notificationStatus = await Native.areNotificationsEnabled();

    if (!mounted) return;

    setState(() {
      enabled = settings['enabled'] == true;
      excludeTrusted = settings['excludeTrusted'] == true;
      threshold = (settings['threshold'] as num).toInt().clamp(2, 20);
      windowMinutes = (settings['window'] as num).toInt().clamp(1, 60);
      history = log;
      notificationsEnabled = notificationStatus;
      loading = false;
    });
  }

  Future<void> _save() async {
    setState(() => saving = true);

    final success = await Native.setRepeatAlertSettings(
      enabled: enabled,
      excludeTrusted: excludeTrusted,
      threshold: threshold,
      window: windowMinutes,
    );

    if (!mounted) return;

    setState(() => saving = false);

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          success ? 'Settings saved successfully' : 'Could not save settings',
        ),
      ),
    );
  }

  Future<void> _requestNotifications() async {
    final granted = await Native.requestNotificationPermission();

    if (!mounted) return;

    setState(() => notificationsEnabled = granted);

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          granted
              ? 'Notifications are enabled'
              : 'Notification permission is not enabled',
        ),
      ),
    );
  }

  Widget _sectionTitle(String title) {
    return Padding(
      padding: const EdgeInsets.only(top: 20, bottom: 8),
      child: Text(
        title,
        style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
      ),
    );
  }

  Widget _historyItem(String entry) {
    final parts = entry.split('\t');
    final number = parts.isNotEmpty ? parts[0] : 'Unknown number';
    final count = parts.length > 1 ? parts[1] : '';
    final minutes = parts.length > 2 ? parts[2] : '';
    final time = parts.length > 3 ? parts[3] : '';

    return Card(
      child: ListTile(
        leading: const CircleAvatar(
          child: Icon(Icons.call_received),
        ),
        title: Text(number.isEmpty ? 'Unknown number' : number),
        subtitle: Text(
          '$count calls within $minutes minutes${time.isNotEmpty ? '\n$time' : ''}',
        ),
        isThreeLine: time.isNotEmpty,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Repeated Call Protection'),
        actions: [
          IconButton(
            tooltip: 'Refresh history',
            onPressed: _load,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                Card(
                  child: SwitchListTile(
                    secondary: const Icon(Icons.notifications_active),
                    title: const Text('Repeated-call alerts'),
                    subtitle: const Text(
                      'Get notified when a number calls repeatedly',
                    ),
                    value: enabled,
                    onChanged: (value) async {
                      setState(() => enabled = value);
                      await _save();
                    },
                  ),
                ),
                Card(
                  child: SwitchListTile(
                    secondary: const Icon(Icons.contacts),
                    title: const Text('Exclude trusted contacts'),
                    subtitle: const Text(
                      'Do not generate repeated-call alerts for saved contacts',
                    ),
                    value: excludeTrusted,
                    onChanged: (value) async {
                      setState(() => excludeTrusted = value);
                      await _save();
                    },
                  ),
                ),
                _sectionTitle('Detection settings'),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Call threshold: $threshold calls',
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                        Slider(
                          value: threshold.toDouble(),
                          min: 2,
                          max: 20,
                          divisions: 18,
                          label: '$threshold calls',
                          onChanged: (value) {
                            setState(() => threshold = value.round());
                          },
                          onChangeEnd: (_) => _save(),
                        ),
                        const Divider(),
                        Text(
                          'Time window: $windowMinutes minutes',
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                        Slider(
                          value: windowMinutes.toDouble(),
                          min: 1,
                          max: 60,
                          divisions: 59,
                          label: '$windowMinutes minutes',
                          onChanged: (value) {
                            setState(() => windowMinutes = value.round());
                          },
                          onChangeEnd: (_) => _save(),
                        ),
                        if (saving)
                          const LinearProgressIndicator(),
                      ],
                    ),
                  ),
                ),
                _sectionTitle('Notification permission'),
                Card(
                  child: ListTile(
                    leading: Icon(
                      notificationsEnabled
                          ? Icons.notifications_active
                          : Icons.notifications_off,
                      color: notificationsEnabled
                          ? Colors.green
                          : Colors.orange,
                    ),
                    title: Text(
                      notificationsEnabled
                          ? 'Notifications enabled'
                          : 'Notifications not enabled',
                    ),
                    subtitle: const Text(
                      'Allow notifications so SpamLocker can alert you.',
                    ),
                    trailing: notificationsEnabled
                        ? const Icon(Icons.check_circle, color: Colors.green)
                        : TextButton(
                            onPressed: _requestNotifications,
                            child: const Text('Enable'),
                          ),
                  ),
                ),
                _sectionTitle('Recent alert history'),
                if (history.isEmpty)
                  const Card(
                    child: Padding(
                      padding: EdgeInsets.all(20),
                      child: Text(
                        'No repeated-call alerts yet. New alerts will appear here.',
                        textAlign: TextAlign.center,
                      ),
                    ),
                  )
                else
                  ...history.map(_historyItem),
                const SizedBox(height: 20),
                OutlinedButton.icon(
                  onPressed: _load,
                  icon: const Icon(Icons.refresh),
                  label: const Text('Refresh alert history'),
                ),
              ],
            ),
    );
  }
}

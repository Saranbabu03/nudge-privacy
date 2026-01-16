import 'package:flutter/material.dart';
import '../data/settings_helper.dart';

class SettingsScreen extends StatefulWidget {
  final Function(bool) onThemeChanged;

  const SettingsScreen({super.key, required this.onThemeChanged});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  bool _isDarkMode = true;
  bool _isVoiceEnabled = true;
  final SettingsHelper _settings = SettingsHelper();

  @override
  void initState() {
    super.initState();
    _loadSettings();
  }

  Future<void> _loadSettings() async {
    final darkMode = await _settings.isDarkMode();
    final voiceEnabled = await _settings.isVoiceEnabled();

    setState(() {
      _isDarkMode = darkMode;
      _isVoiceEnabled = voiceEnabled;
    });
  }

  Future<void> _toggleDarkMode(bool value) async {
    await _settings.setDarkMode(value);
    setState(() => _isDarkMode = value);
    widget.onThemeChanged(value);
  }

  Future<void> _toggleVoice(bool value) async {
    await _settings.setVoiceEnabled(value);
    setState(() => _isVoiceEnabled = value);
  }

  void _showRingtoneInfo() {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Ringtone Selection'),
        content: const Text(
          'Default system notification sound will be used for reminders. '
          'You can change your device notification sound in Android Settings > Sound & Vibration > Notification Sound.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('OK'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Settings'),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () => Navigator.pop(context),
        ),
      ),
      body: ListView(
        children: [
          const SizedBox(height: 20),
          
          // Appearance Section
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: Text(
              'APPEARANCE',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.bold,
                color: Colors.grey,
              ),
            ),
          ),
          SwitchListTile(
            title: const Text('Dark Mode'),
            subtitle: Text(_isDarkMode ? 'Dark theme enabled' : 'Light theme enabled'),
            value: _isDarkMode,
            onChanged: _toggleDarkMode,
            secondary: Icon(
              _isDarkMode ? Icons.dark_mode : Icons.light_mode,
              color: Theme.of(context).colorScheme.primary,
            ),
          ),
          const Divider(),

          // Voice Section
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: Text(
              'VOICE ASSISTANT',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.bold,
                color: Colors.grey,
              ),
            ),
          ),
          SwitchListTile(
            title: const Text('Voice Enabled'),
            subtitle: Text(
              _isVoiceEnabled
                  ? 'Voice prompts after call ends'
                  : 'Text dialog after call ends',
            ),
            value: _isVoiceEnabled,
            onChanged: _toggleVoice,
            secondary: Icon(
              _isVoiceEnabled ? Icons.mic : Icons.mic_off,
              color: Theme.of(context).colorScheme.primary,
            ),
          ),
          const Divider(),

          // Notifications Section
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: Text(
              'NOTIFICATIONS',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.bold,
                color: Colors.grey,
              ),
            ),
          ),
          ListTile(
            leading: Icon(
              Icons.notifications_active,
              color: Theme.of(context).colorScheme.primary,
            ),
            title: const Text('Reminder Ringtone'),
            subtitle: const Text('System default notification sound'),
            trailing: const Icon(Icons.info_outline),
            onTap: _showRingtoneInfo,
          ),
          const Divider(),

          // About Section
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: Text(
              'ABOUT',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.bold,
                color: Colors.grey,
              ),
            ),
          ),
          const ListTile(
            leading: Icon(Icons.info),
            title: Text('Version'),
            subtitle: Text('1.0.0'),
          ),
          const ListTile(
            leading: Icon(Icons.security),
            title: Text('Permissions'),
            subtitle: Text('Phone, Microphone, Notifications'),
          ),
        ],
      ),
    );
  }
}

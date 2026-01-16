import 'package:shared_preferences/shared_preferences.dart';

class SettingsHelper {
  static final SettingsHelper _instance = SettingsHelper._internal();
  factory SettingsHelper() => _instance;
  SettingsHelper._internal();

  static const String _keyDarkMode = 'dark_mode';
  static const String _keyVoiceEnabled = 'voice_enabled';
  static const String _keyRingtoneUri = 'ringtone_uri';

  // Dark Mode
  Future<bool> isDarkMode() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_keyDarkMode) ?? true; // Default to dark mode
  }

  Future<void> setDarkMode(bool value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_keyDarkMode, value);
  }

  // Voice Enabled
  Future<bool> isVoiceEnabled() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_keyVoiceEnabled) ?? true; // Default to voice enabled
  }

  Future<void> setVoiceEnabled(bool value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_keyVoiceEnabled, value);
  }

  // Ringtone URI
  Future<String?> getRingtoneUri() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_keyRingtoneUri);
  }

  Future<void> setRingtoneUri(String uri) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_keyRingtoneUri, uri);
  }

  Future<void> clearRingtone() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_keyRingtoneUri);
  }
}

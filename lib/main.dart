import 'dart:io';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter_foreground_task/flutter_foreground_task.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:system_alert_window/system_alert_window.dart';
import 'package:android_alarm_manager_plus/android_alarm_manager_plus.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:phone_state/phone_state.dart';
import 'package:sound_mode/sound_mode.dart';
import 'package:call_log/call_log.dart';
import 'package:timezone/data/latest_all.dart' as tz;
import 'package:timezone/timezone.dart' as tz;
import 'package:flutter_local_notifications/flutter_local_notifications.dart' as fln;

// Your local imports
import 'data/database_helper.dart';
import 'data/reminder.dart';
import 'data/settings_helper.dart';
import 'logic/foreground_handler.dart';
import 'logic/voice_assistant.dart';
import 'screens/settings_screen.dart';

final FlutterLocalNotificationsPlugin flutterLocalNotificationsPlugin =
FlutterLocalNotificationsPlugin();

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await AndroidAlarmManager.initialize();

  // Initialize timezone
  tz.initializeTimeZones();

  // Initialize notifications with proper settings
  const AndroidInitializationSettings initializationSettingsAndroid =
      AndroidInitializationSettings('@mipmap/ic_launcher');
  const InitializationSettings initializationSettings =
      InitializationSettings(android: initializationSettingsAndroid);
  await flutterLocalNotificationsPlugin.initialize(initializationSettings,
      onDidReceiveNotificationResponse: (details) async {
    print("NOTIFICATION TAP: ${details.payload}");
  });

  // Create notification channel with sound and high priority
  const AndroidNotificationChannel channel = AndroidNotificationChannel(
    'callnudge_channel',
    'CallNudge Reminders',
    description: 'Reminders for your calls',
    importance: Importance.max,
    playSound: true,
    enableVibration: true,
    enableLights: true,
    showBadge: true,
  );

  final androidPlugin = flutterLocalNotificationsPlugin
      .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin>();
  
  if (androidPlugin != null) {
    await androidPlugin.createNotificationChannel(channel);
    print("DEBUG: Notification channel created successfully");
  }

  runApp(const CallNudgeApp());
}

class CallNudgeApp extends StatefulWidget {
  const CallNudgeApp({super.key});

  @override
  State<CallNudgeApp> createState() => _CallNudgeAppState();
}

class _CallNudgeAppState extends State<CallNudgeApp> {
  bool _isDarkMode = true;

  @override
  void initState() {
    super.initState();
    _loadTheme();
  }

  Future<void> _loadTheme() async {
    final isDark = await SettingsHelper().isDarkMode();
    setState(() => _isDarkMode = isDark);
  }

  void _onThemeChanged(bool isDark) {
    setState(() => _isDarkMode = isDark);
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'CallNudge',
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(
          seedColor: Colors.deepPurple,
          brightness: _isDarkMode ? Brightness.dark : Brightness.light,
        ),
        useMaterial3: true,
      ),
      home: DashboardScreen(onThemeChanged: _onThemeChanged),
    );
  }
}

class DashboardScreen extends StatefulWidget {
  final Function(bool) onThemeChanged;

  const DashboardScreen({super.key, required this.onThemeChanged});

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  List<Reminder> _reminders = [];
  bool _uiWasInCall = false;
  bool _callWasAnswered = false;
  String? _cachedNumber;

  @override
  void initState() {
    super.initState();
    _checkPermissions();
    _initForegroundTask();
    _loadReminders();
    _startUiStateListener();
    _scheduleAllReminders(); // Schedule pending reminders at startup
  }

  void _startUiStateListener() {
    PhoneState.stream.listen((state) {
      if (state.status == PhoneStateStatus.CALL_INCOMING) {
        _uiWasInCall = true;
        _callWasAnswered = false;
        if (state.number != null) _cachedNumber = state.number;
      }

      if (state.status == PhoneStateStatus.CALL_STARTED) {
        _uiWasInCall = true;
        _callWasAnswered = true;
        if (state.number != null) _cachedNumber = state.number;
      }

      if ((state.status == PhoneStateStatus.NOTHING ||
          state.status == PhoneStateStatus.CALL_ENDED) &&
          _uiWasInCall) {
        if (_callWasAnswered) {
          final phoneNumber = _cachedNumber;
          _cachedNumber = null;
          _uiWasInCall = false;
          _callWasAnswered = false;
          _triggerCallInteraction(phoneNumber);
        } else {
          _uiWasInCall = false;
          _callWasAnswered = false;
          _cachedNumber = null;
        }
      }

      setState(() {
        // State is tracked by _uiWasInCall and _callWasAnswered
      });
    });
  }

  Future<void> _triggerCallInteraction(String? number) async {
    await Future.delayed(const Duration(seconds: 3));

    try {
      bool wasAnswered = await _verifyCallWasAnswered(number);
      if (!wasAnswered) return;

      // Check if voice is enabled
      bool voiceEnabled = await SettingsHelper().isVoiceEnabled();

      if (!voiceEnabled) {
        // Show dialog for text input
        _showReminderDialog(number);
        return;
      }

      String ringerName = 'normal';
      try {
        final ringerStatus =
            await SoundMode.ringerModeStatus.timeout(const Duration(seconds: 2));
        ringerName = ringerStatus.name.toLowerCase();
      } catch (_) {}

      bool isSilent = ringerName == 'silent' || ringerName == 'vibrate';

      if (isSilent) {
        _showReminderDialog(number);
      } else {
        await _startVoiceFlow(number);
      }
    } catch (e) {
      print("UI_HANDLER ERROR: $e");
      _showReminderDialog(number);
    }
  }

  Future<void> _startVoiceFlow(String? number) async {
    final va = VoiceAssistant();

    await va.speak(
        "Would you like to add a reminder for this call? Please say Yes or No.");
    await Future.delayed(const Duration(milliseconds: 1000));
    final response = await va.listen(seconds: 7);

    if (response != null && _isPositive(response)) {
      await va.speak("What is the reminder about?");
      await Future.delayed(const Duration(milliseconds: 1500));
      print("UI_HANDLER: Listening for description...");
      final description = await va.listen(seconds: 10);

      if (description != null && description.trim().isNotEmpty) {
        await va.speak("Got it. And for what time?");
        await Future.delayed(const Duration(milliseconds: 1200));
        print("UI_HANDLER: Listening for time...");
        final timeResponse = await va.listen(seconds: 8);

        final fullTask = (timeResponse != null && timeResponse.trim().isNotEmpty)
            ? "$description $timeResponse"
            : description;

        await _saveReminder(number, fullTask);
      } else {
        await va.speak("I didn't hear the details. Opening screen options.");
        _showReminderDialog(number);
      }
    } else if (response != null && _isNegative(response)) {
      await va.speak("Okay, no reminder set.");
    } else {
      await va.speak("I couldn't hear you clearly. Opening options on screen.");
      _showReminderDialog(number);
    }
  }

  bool _isPositive(String text) {
    final lower = text.trim().toLowerCase();

    // Matches "yes", "yeah", "s", "es", "ok", "sure", "yup", "y"
    // \b ensures we match "s" as a word, not the 's' in "cats"
    final positivePattern = RegExp(r'\b(yes|yeah|yep|ok|yess|okay|sure|yup|y||ss|s|es|affirmative)\b');

    return positivePattern.hasMatch(lower);
  }

  bool _isNegative(String text) {
    final lower = text.trim().toLowerCase();

    // Matches "no", "nope", "nah", "na", "know", "not"
    // Added "know" and "na" because engines often mishear "no" as those
    final negativePattern = RegExp(r'\b(no|nope|nah|na|know|not|negative|no thanks)\b');

    return negativePattern.hasMatch(lower);
  }
  Future<void> _saveReminder(String? number, String task) async {
    final va = VoiceAssistant();

    print("UI_HANDLER: Saving Reminder: $task");

    final timestamp = _parseTimeFromText(task);

    if (_reminders.length >= 200) {
      final oldest = _reminders.last;
      if (oldest.id != null) {
        await DatabaseHelper().deleteReminder(oldest.id!);
        print("UI_HANDLER: 200 limit reached. Oldest reminder deleted.");
      }
    }

    final reminder = Reminder(
      phoneNumber: number,
      taskDescription: task,
      timestamp: timestamp.millisecondsSinceEpoch,
    );

    await DatabaseHelper().insertReminder(reminder);
    _loadReminders();
    _scheduleReminder(reminder); // <-- Schedule notification

    final diff = timestamp.difference(DateTime.now());
    String timeConfirmation;
    if (diff.inSeconds < 1) {
      timeConfirmation = "right now";
    } else if (diff.inMinutes < 60) {
      timeConfirmation =
      "in ${diff.inMinutes == 0 ? 1 : diff.inMinutes} ${diff.inMinutes <= 1 ? 'minute' : 'minutes'}";
    } else {
      final ampm = timestamp.hour >= 12 ? "PM" : "AM";
      int displayHour =
      timestamp.hour > 12 ? timestamp.hour - 12 : (timestamp.hour == 0 ? 12 : timestamp.hour);
      timeConfirmation =
      "at $displayHour:${timestamp.minute.toString().padLeft(2, '0')} $ampm";
    }

    await va.speak("Reminder saved for $timeConfirmation.");
  }

  DateTime _parseTimeFromText(String text) {
    final now = DateTime.now();
    final lower = text.toLowerCase();

    final relRegex =
    RegExp(r'(?:in|after)?\s*(\d+)\s*(min|minute|minutes|hr|hour|hours)');
    final relMatch = relRegex.firstMatch(lower);
    if (relMatch != null) {
      int val = int.parse(relMatch.group(1)!);
      String unit = relMatch.group(2)!;
      if (unit.startsWith('h')) return now.add(Duration(hours: val));
      return now.add(Duration(minutes: val));
    }

    final abs12Regex = RegExp(r'(\d{1,2})(?::(\d{2}))?\s*(am|pm)');
    final abs12Match = abs12Regex.firstMatch(lower);
    if (abs12Match != null) {
      int hour = int.parse(abs12Match.group(1)!);
      int minute = abs12Match.group(2) != null ? int.parse(abs12Match.group(2)!) : 0;
      String meridiem = abs12Match.group(3)!;
      if (meridiem == 'pm' && hour != 12) hour += 12;
      if (meridiem == 'am' && hour == 12) hour = 0;
      return DateTime(now.year, now.month, now.day, hour, minute);
    }

    final abs24Regex = RegExp(r'(\d{1,2}):(\d{2})');
    final abs24Match = abs24Regex.firstMatch(lower);
    if (abs24Match != null) {
      int hour = int.parse(abs24Match.group(1)!);
      int minute = int.parse(abs24Match.group(2)!);
      return DateTime(now.year, now.month, now.day, hour, minute);
    }

    return now.add(const Duration(minutes: 15));
  }

  Future<void> _scheduleReminder(Reminder reminder) async {
    final scheduleTime =
        tz.TZDateTime.fromMillisecondsSinceEpoch(tz.local, reminder.timestamp);

    print("DEBUG: Scheduling reminder '${reminder.taskDescription}' at $scheduleTime");
    print("DEBUG: Current time: ${DateTime.now()}");
    print("DEBUG: Reminder ID: ${reminder.timestamp}");

    final now = DateTime.now();
    final reminderTime = DateTime.fromMillisecondsSinceEpoch(reminder.timestamp);
    
    if (reminderTime.isBefore(now)) {
      print("DEBUG: Time already passed, showing immediately");
      _showImmediateReminder(reminder);
      return;
    }

    try {
      await flutterLocalNotificationsPlugin.zonedSchedule(
        reminder.timestamp,
        '🔔 CallNudge Reminder',
        reminder.taskDescription,
        scheduleTime,
        const fln.NotificationDetails(
          android: fln.AndroidNotificationDetails(
            'callnudge_channel',
            'CallNudge Reminders',
            channelDescription: 'Reminders for your calls',
            importance: fln.Importance.max,
            priority: fln.Priority.high,
            fullScreenIntent: true,
            playSound: true,
            enableVibration: true,
            ticker: 'CallNudge Reminder!',
            visibility: fln.NotificationVisibility.public,
            autoCancel: false,
            ongoing: false,
          ),
        ),
        payload: reminder.taskDescription,
        androidScheduleMode: fln.AndroidScheduleMode.exactAllowWhileIdle,
      );

      print("DEBUG: ✅ Reminder scheduled successfully for $scheduleTime");
    } catch (e) {
      print("DEBUG: ❌ Error scheduling reminder: $e");
    }
  }

  Future<void> _showImmediateReminder(Reminder reminder) async {
    print("DEBUG: Showing immediate notification for '${reminder.taskDescription}'");
    try {
      await flutterLocalNotificationsPlugin.show(
        reminder.timestamp,
        '🔔 CallNudge Reminder',
        reminder.taskDescription,
        const fln.NotificationDetails(
          android: fln.AndroidNotificationDetails(
            'callnudge_channel',
            'CallNudge Reminders',
            channelDescription: 'Reminders for your calls',
            importance: fln.Importance.max,
            priority: fln.Priority.high,
            fullScreenIntent: true,
            playSound: true,
            enableVibration: true,
            ticker: 'CallNudge Reminder!',
            visibility: fln.NotificationVisibility.public,
            autoCancel: false,
            ongoing: false,
          ),
        ),
        payload: reminder.taskDescription,
      );
      print("DEBUG: ✅ Immediate reminder shown successfully");
    } catch (e) {
      print("DEBUG: ❌ Error showing immediate reminder: $e");
    }
  }

  Future<void> _scheduleAllReminders() async {
    print("DEBUG: Scheduling all pending reminders...");
    final reminders = await DatabaseHelper().getReminders();
    print("DEBUG: Found ${reminders.length} reminders to schedule");
    for (var reminder in reminders) {
      _scheduleReminder(reminder);
    }
  }



  void _showReminderDialog(String? number) {
    final descController = TextEditingController();
    final timeController = TextEditingController();

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) {
        // Auto-dismiss after 8 seconds
        Future.delayed(const Duration(seconds: 8), () {
          if (context.mounted && Navigator.canPop(context)) {
            Navigator.pop(context);
            print("DEBUG: Dialog auto-dismissed after 8 seconds (no response)");
          }
        });

        return AlertDialog(
          title: const Text('Set Reminder'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'For: ${number ?? "Unknown"}',
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 8),
                const Text(
                  'Auto-closes in 8 seconds',
                  style: TextStyle(fontSize: 12, color: Colors.grey),
                ),
                const SizedBox(height: 16),
                TextField(
                  controller: descController,
                  autofocus: true,
                  decoration: const InputDecoration(
                    labelText: 'Description',
                    hintText: 'What is this reminder about?',
                    border: OutlineInputBorder(),
                  ),
                  maxLines: 2,
                ),
                const SizedBox(height: 16),
                TextField(
                  controller: timeController,
                  decoration: const InputDecoration(
                    labelText: 'Time',
                    hintText: 'e.g., in 30 minutes, 3:30 pm',
                    border: OutlineInputBorder(),
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              onPressed: () async {
                if (descController.text.trim().isEmpty) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('Please enter a description')),
                  );
                  return;
                }

                final fullTask = timeController.text.trim().isEmpty
                    ? descController.text.trim()
                    : '${descController.text.trim()} ${timeController.text.trim()}';

                await _saveReminder(number, fullTask);
                if (context.mounted) Navigator.pop(context);
              },
              child: const Text('Save'),
            ),
          ],
        );
      },
    );
  }

  Future<bool> _verifyCallWasAnswered(String? number) async {
    try {
      Iterable<CallLogEntry> entries = await CallLog.get();
      if (entries.isEmpty) return false;
      final latest = entries.first;
      return (latest.duration != null && latest.duration! > 0);
    } catch (e) {
      return false;
    }
  }

  Future<void> _checkPermissions() async {
    await [
      Permission.phone,
      Permission.contacts,
      Permission.microphone,
      Permission.notification,
    ].request();

    if (Platform.isAndroid) {
      if (!await Permission.systemAlertWindow.isGranted)
        await Permission.systemAlertWindow.request();
    }
  }

  Future<void> _initForegroundTask() async {
    FlutterForegroundTask.init(
      androidNotificationOptions: AndroidNotificationOptions(
        channelId: 'call_monitoring',
        channelName: 'Call Monitoring',
        channelImportance: NotificationChannelImportance.LOW,
      ),
      iosNotificationOptions: const IOSNotificationOptions(),
      foregroundTaskOptions: ForegroundTaskOptions(
        eventAction: ForegroundTaskEventAction.repeat(5000),
        autoRunOnBoot: true,
      ),
    );

    if (!await FlutterForegroundTask.isRunningService) {
      await FlutterForegroundTask.startService(
        notificationTitle: 'CallNudge Active',
        notificationText: 'Monitoring calls...',
        callback: startCallback,
      );
    }
  }

  Future<void> _loadReminders() async {
    final reminders = await DatabaseHelper().getReminders();
    setState(() => _reminders = reminders);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Row(
          children: [
            Image.asset(
              'CN.jpeg',
              height: 40,
              width: 40,
              errorBuilder: (context, error, stackTrace) {
                return const Icon(Icons.phone_callback, size: 32);
              },
            ),
            const SizedBox(width: 12),
            const Text('CallNudge'),
          ],
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.settings),
            onPressed: () {
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (context) => SettingsScreen(
                    onThemeChanged: widget.onThemeChanged,
                  ),
                ),
              );
            },
          ),
        ],
      ),
      body: _reminders.isEmpty
          ? const Center(child: Text("No reminders yet"))
          : ListView.builder(
        itemCount: _reminders.length,
        itemBuilder: (context, index) {
          final reminder = _reminders[index];

          return Card(
            margin:
            const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
            child: ListTile(
              leading:
              const Icon(Icons.alarm, color: Colors.deepPurpleAccent),
              title: Text(
                reminder.taskDescription,
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
              subtitle: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text("Phone: ${reminder.phoneNumber ?? "Unknown"}"),
                  Text(
                    "Alarm at: ${DateTime.fromMillisecondsSinceEpoch(reminder.timestamp).toString().substring(11, 16)}",
                    style: const TextStyle(
                        color: Colors.deepPurpleAccent,
                        fontWeight: FontWeight.bold),
                  ),
                ],
              ),
              trailing: IconButton(
                icon: const Icon(Icons.delete, color: Colors.redAccent),
                onPressed: () async {
                  if (reminder.id != null) {
                    await DatabaseHelper().deleteReminder(reminder.id!);
                    _loadReminders();
                  }
                },
              ),
            ),
          );
        },
      ),
    );
  }
}

@pragma('vm:entry-point')
void onOverlayClick(String tag) {
  if (tag == "close_btn") SystemAlertWindow.closeSystemWindow();
}

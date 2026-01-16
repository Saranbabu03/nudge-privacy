import 'dart:async';
import 'package:flutter_foreground_task/flutter_foreground_task.dart';
import 'package:phone_state/phone_state.dart';
import 'package:system_alert_window/system_alert_window.dart';
import 'package:android_alarm_manager_plus/android_alarm_manager_plus.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart' as fln;
import '../data/database_helper.dart';
import '../data/reminder.dart';
import 'voice_assistant.dart';

@pragma('vm:entry-point')
void startCallback() {
  print("BG_HANDLER: startCallback triggered");
  FlutterForegroundTask.setTaskHandler(CallHandler());
}

final fln.FlutterLocalNotificationsPlugin flutterLocalNotificationsPlugin =
fln.FlutterLocalNotificationsPlugin();

@pragma('vm:entry-point')
Future<void> alarmCallback() async {
  final fln.FlutterLocalNotificationsPlugin notificationsPlugin = fln.FlutterLocalNotificationsPlugin();

  const fln.AndroidInitializationSettings androidSettings = fln.AndroidInitializationSettings('@mipmap/ic_launcher');
  const fln.InitializationSettings initSettings = fln.InitializationSettings(android: androidSettings);
  await notificationsPlugin.initialize(initSettings);

  // Define and create the Notification Channel (Essential for Sound/Visibility)
  const fln.AndroidNotificationChannel channel = fln.AndroidNotificationChannel(
    'reminders',
    'Call Reminders',
    description: 'Reminders for calls',
    importance: fln.Importance.max,
    playSound: true,
    enableVibration: true,
  );

  await notificationsPlugin
      .resolvePlatformSpecificImplementation<fln.AndroidFlutterLocalNotificationsPlugin>()
      ?.createNotificationChannel(channel);

  final fln.AndroidNotificationDetails androidDetails = fln.AndroidNotificationDetails(
    channel.id,
    channel.name,
    channelDescription: channel.description,
    importance: fln.Importance.max,
    priority: fln.Priority.high,
    playSound: true,
    ticker: 'CallNudge Reminder!',
    fullScreenIntent: true,
  );

  final fln.NotificationDetails platformDetails = fln.NotificationDetails(android: androidDetails);

  await notificationsPlugin.show(
    0,
    'CallNudge Reminder',
    'Time to follow up on your call!',
    platformDetails,
    payload: 'Reminder',
  );

  print("ALARM CALLBACK: Notification triggered ✅");
}

class CallHandler extends TaskHandler {
  StreamSubscription<PhoneState>? _phoneStateSubscription;
  final VoiceAssistant _voiceAssistant = VoiceAssistant();
  bool _wasInCall = false;

  @override
  Future<void> onStart(DateTime timestamp, TaskStarter taskStarter) async {
    _phoneStateSubscription = PhoneState.stream.listen((state) {
      if (state.status == PhoneStateStatus.CALL_INCOMING ||
          state.status == PhoneStateStatus.CALL_STARTED) {
        _wasInCall = true;
      }

      if ((state.status == PhoneStateStatus.NOTHING ||
          state.status == PhoneStateStatus.CALL_ENDED) &&
          _wasInCall) {
        _wasInCall = false;
        _handlePostCall(state.number);
      }
    });
  }

  Future<void> _handlePostCall(String? number) async {
    final va = _voiceAssistant;
    final ph = number ?? "Unknown";

    await va.speak("Would you like to add a reminder for this call?");
    String? yesNo = await va.listen(seconds: 10);

    if (yesNo == null || !yesNo.toLowerCase().contains("yes")) {
      if (yesNo == null) _showOverlay(ph);
      return;
    }

    await va.speak("What should I remind you about?");
    final desc = await va.listen(seconds: 8);

    await va.speak("When should I remind you?");
    final timeSpoken = await va.listen(seconds: 8);

    DateTime remindAt = _parseTime(timeSpoken);

    final reminder = Reminder(
      phoneNumber: number,
      taskDescription: desc ?? "Follow up",
      timestamp: remindAt.millisecondsSinceEpoch,
    );

    await DatabaseHelper().insertReminder(reminder);
    final int alarmId = reminder.hashCode & 0x7FFFFFFF;
    await AndroidAlarmManager.oneShot(
      remindAt.difference(DateTime.now()),
      alarmId,
      alarmCallback,
      exact: true,
      wakeup: true,
    );

    await va.speak("Reminder saved.");
  }

  DateTime _parseTime(String? timeSpoken) {
    DateTime remindAt = DateTime.now().add(const Duration(minutes: 15));
    if (timeSpoken == null) return remindAt;

    final lower = timeSpoken.toLowerCase();
    final minMatch = RegExp(r'(\d+)\s*(minute|min)').firstMatch(lower);
    if (minMatch != null) {
      return DateTime.now().add(Duration(minutes: int.parse(minMatch.group(1)!)));
    }
    return remindAt;
  }

  void _showOverlay(String number) {
    SystemAlertWindow.showSystemWindow(
      height: 200, width: 300,
      gravity: SystemWindowGravity.TOP,
      notificationTitle: "CallNudge",
      notificationBody: "Remind for $number?",
      prefMode: SystemWindowPrefMode.OVERLAY,
    );
  }

  @override
  Future<void> onRepeatEvent(DateTime timestamp) async {}

  @override
  Future<void> onDestroy(DateTime timestamp, bool isUserAction) async {
    _phoneStateSubscription?.cancel();
    _voiceAssistant.stop();
  }
}
import 'dart:io' show Platform;

import 'package:flutter/material.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/data/latest.dart' as tz;
import 'package:timezone/timezone.dart' as tz;

/// Daily practice reminders. The saved times (prefs `reminder_times`, "HH:MM")
/// are the source of truth; the plugin's scheduled notifications follow them.
///
/// Android shows a notification even when the app is open, so there the
/// reminders are unscheduled while the app is in the foreground
/// ([onAppForeground]) and scheduled again when it goes to the background
/// ([onAppBackground]). iOS already hides them in the foreground, so iOS keeps
/// them scheduled all the time.
class ReminderService {
  static const _key = 'reminder_times';
  static final plugin = FlutterLocalNotificationsPlugin();
  static Future<void>? _init;

  static bool get _suppressInForeground => Platform.isAndroid;

  static Future<void> ensureInitialized() => _init ??= _initialize();

  static Future<void> _initialize() async {
    tz.initializeTimeZones();
    await plugin.initialize(
      settings: const InitializationSettings(
        android: AndroidInitializationSettings('@mipmap/ic_launcher'),
        // No permission prompt on init; asked when the user sets a reminder.
        iOS: DarwinInitializationSettings(
          requestAlertPermission: false,
          requestBadgePermission: false,
          requestSoundPermission: false,
        ),
      ),
    );
    await plugin
        .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin>()
        ?.createNotificationChannel(const AndroidNotificationChannel(
          'reminder_channel_id',
          'Daily Motivation',
          description: 'Channel for daily motivational reminders',
          importance: Importance.max,
        ));
  }

  /// Saved reminder times, sorted. On first run after this change, imports the
  /// reminders scheduled by older versions (id = epoch seconds of first fire).
  static Future<List<TimeOfDay>> load() async {
    await ensureInitialized();
    final prefs = await SharedPreferences.getInstance();
    final saved = prefs.getStringList(_key);
    if (saved != null) return _decode(saved);

    final legacy = await plugin.pendingNotificationRequests();
    final times = {
      for (final n in legacy)
        TimeOfDay.fromDateTime(
            DateTime.fromMillisecondsSinceEpoch(n.id * 1000))
    }.toList();
    await _save(times);
    await plugin.cancelAll(); // replace legacy ids with stable per-time ids
    if (!_suppressInForeground) await _scheduleAll(times);
    return _decode(_encode(times));
  }

  /// Adds a daily reminder. Throws if the OS refuses to schedule it.
  static Future<void> add(TimeOfDay time) async {
    final times = await load();
    if (times.contains(time)) return;
    // Schedule now even on Android so a scheduling error surfaces here; the app
    // is open, so unschedule again until it goes to the background.
    await _schedule(time);
    if (_suppressInForeground) await plugin.cancel(id: _id(time));
    await _save([...times, time]);
  }

  static Future<void> remove(TimeOfDay time) async {
    await _save((await load())..remove(time));
    await plugin.cancel(id: _id(time));
  }

  static Future<void> clear() async {
    await _save([]);
    await plugin.cancelAll();
  }

  static Future<void> onAppForeground() async {
    if (!_suppressInForeground) return;
    await load(); // runs the one-time import before anything is cancelled
    await plugin.cancelAll();
  }

  static Future<void> onAppBackground() async {
    if (!_suppressInForeground) return;
    await _scheduleAll(await load());
  }

  static Future<void> _scheduleAll(List<TimeOfDay> times) async {
    for (final t in times) {
      try {
        await _schedule(t);
      } catch (e) {
        debugPrint('ReminderService: could not schedule $t: $e');
      }
    }
  }

  static Future<void> _schedule(TimeOfDay time) async {
    final now = DateTime.now();
    var first = DateTime(now.year, now.month, now.day, time.hour, time.minute);
    if (first.isBefore(now)) first = first.add(const Duration(days: 1));

    await plugin.zonedSchedule(
      id: _id(time),
      title: 'Math Practice Time',
      body: "It's time! You set this reminder to practice math now.",
      scheduledDate: tz.TZDateTime.from(first, tz.local),
      notificationDetails: const NotificationDetails(
        android: AndroidNotificationDetails(
          'reminder_channel_id',
          'Daily Motivation',
          channelDescription: 'Channel for daily motivational reminders',
          importance: Importance.max,
          priority: Priority.high,
          showWhen: true,
          enableVibration: true,
          playSound: true,
          largeIcon: DrawableResourceAndroidBitmap('@mipmap/ic_launcher'),
        ),
        iOS: DarwinNotificationDetails(
          presentAlert: true,
          presentBadge: false,
          presentSound: true,
        ),
      ),
      androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
      payload: 'daily_reminder_${_id(time)}',
      matchDateTimeComponents: DateTimeComponents.time,
    );
  }

  static int _id(TimeOfDay t) => t.hour * 60 + t.minute;

  static Future<void> _save(List<TimeOfDay> times) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(_key, _encode(times));
  }

  static List<String> _encode(List<TimeOfDay> times) => [
        for (final t in times)
          '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}'
      ]..sort();

  static List<TimeOfDay> _decode(List<String> saved) => [
        for (final s in saved)
          TimeOfDay(
              hour: int.parse(s.substring(0, 2)),
              minute: int.parse(s.substring(3)))
      ];
}

import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/timezone.dart' as tz;

import '../util/fmt.dart';

/// A notification on the morning rent is due, every month.
class Reminder {
  static final _plugin = FlutterLocalNotificationsPlugin();
  static bool _ready = false;
  static const _months = 12;

  static Future<void> _init() async {
    if (_ready) return;
    await _plugin.initialize(
      settings: const InitializationSettings(
        android: AndroidInitializationSettings('ic_notification'),
        iOS: DarwinInitializationSettings(
          requestAlertPermission: false,
          requestBadgePermission: false,
          requestSoundPermission: false,
        ),
      ),
    );
    _ready = true;
  }

  static Future<bool> askPermission() async {
    await _init();
    final android = _plugin
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >();
    if (android != null) {
      return await android.requestNotificationsPermission() ?? true;
    }
    final ios = _plugin
        .resolvePlatformSpecificImplementation<
          IOSFlutterLocalNotificationsPlugin
        >();
    return await ios?.requestPermissions(alert: true, sound: true) ?? false;
  }

  /// Lines up the coming months, or none. Called at every start, so they
  /// never run out while the app is in use.
  static Future<void> plan({required bool on, required int dueDay}) async {
    try {
      await _init();
      await _plugin.cancelAll();
      if (!on) return;
      for (final (i, at) in reminderTimes(DateTime.now(), dueDay).indexed) {
        await _plugin.zonedSchedule(
          id: i,
          title: 'আজ ভাড়া নেওয়ার দিন',
          body: 'কার কত বাকি, অ্যাপে দেখে নিন।',
          scheduledDate: tz.TZDateTime.from(at, tz.UTC),
          notificationDetails: const NotificationDetails(
            android: AndroidNotificationDetails('rent_day', 'ভাড়ার দিন'),
            iOS: DarwinNotificationDetails(),
          ),
          androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        );
      }
    } catch (e) {
      debugPrint('reminder: $e');
    }
  }
}

/// Nine in the morning on the due day, for the next year.
List<DateTime> reminderTimes(DateTime now, int dueDay) {
  final month = ymd(now).substring(0, 7);
  return [
    for (var i = 0; i <= Reminder._months; i++)
      if (DateTime.parse(
            '${addMonth(month, i)}-${dueDay.toString().padLeft(2, '0')} 09:00',
          )
          case final at when at.isAfter(now))
        at,
  ];
}

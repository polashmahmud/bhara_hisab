import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:path/path.dart' as p;
import 'package:timezone/timezone.dart' as tz;

import '../platform.dart';
import '../util/fmt.dart';

/// A notification on the morning rent is due, every month.
class Reminder {
  static final _plugin = FlutterLocalNotificationsPlugin();
  static bool _ready = false;
  static const _months = 12;

  static Future<void> _init() async {
    if (_ready) return;
    await _plugin.initialize(
      settings: InitializationSettings(
        android: const AndroidInitializationSettings('ic_notification'),
        iOS: const DarwinInitializationSettings(
          requestAlertPermission: false,
          requestBadgePermission: false,
          requestSoundPermission: false,
        ),
        windows: isWindows ? _windows() : null,
      ),
    );
    _ready = true;
  }

  static WindowsInitializationSettings _windows() =>
      WindowsInitializationSettings(
        appName: 'ভাড়া হিসাব',
        appUserModelId: 'PolashMahmud.BharaHisab.Desktop',
        guid: '7d0c3f0e-5b0b-4c39-9f57-1c1f5a0e8b62',
        iconPath: p.join(
          p.dirname(Platform.resolvedExecutable),
          'data',
          'flutter_assets',
          'assets',
          'icon',
          'icon.png',
        ),
      );

  static Future<bool> askPermission() async {
    // Windows does not ask.
    if (isWindows) return true;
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
  /// never run out while the app is in use. False when it could not be done.
  static Future<bool> plan({required bool on, required int dueDay}) async {
    // A closed web page cannot show one.
    if (kIsWeb) return false;
    try {
      await _init();
      await _plugin.cancelAll();
      if (!on) return true;
      for (final (i, at) in reminderTimes(DateTime.now(), dueDay).indexed) {
        await _plugin.zonedSchedule(
          id: i,
          title: 'আজ ভাড়া নেওয়ার দিন',
          body: 'কার কত বাকি, অ্যাপে দেখে নিন।',
          scheduledDate: tz.TZDateTime.from(at, tz.UTC),
          notificationDetails: const NotificationDetails(
            android: AndroidNotificationDetails('rent_day', 'ভাড়ার দিন'),
            iOS: DarwinNotificationDetails(),
            windows: WindowsNotificationDetails(),
          ),
          androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        );
      }
      return true;
    } catch (e) {
      debugPrint('reminder: $e');
      return false;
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

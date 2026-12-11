import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:material_ui/material_ui.dart';
import 'package:timezone/data/latest_all.dart' as tz;
import 'package:timezone/timezone.dart' as tz;

/// Daily mood reminder (v1.0.0 — Settings).
///
/// A REAL daily local notification, scheduled on-device with
/// flutter_local_notifications: every day at the time picked in
/// Settings the phone shows "How are you feeling?" — tapping it
/// opens the app. No server, no account, nothing leaves the
/// device.
///
/// Honest limits (see Settings for the user-facing note):
/// - The OS notification permission must be granted. Enabling the
///   reminder in Settings requests it; if the user denies it the
///   toggle flips back off and Settings says so plainly.
/// - On Android 12+ the schedule uses
///   [AndroidScheduleMode.inexactAllowWhileIdle] on purpose, so no
///   exact-alarm permission is needed — the reminder may land a
///   few minutes late while the phone dozes.
/// - Every call is best-effort and never throws: on web (where
///   this plugin has no implementation) and in tests the methods
///   just return false / do nothing, and the app keeps working.
class ReminderService {
  ReminderService._();

  static final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();

  static bool _initialized = false;

  /// One notification id for the daily reminder. Re-scheduling
  /// with the same id replaces the previous daily slot.
  static const int notificationId = 0;

  static const String _channelId = 'mood_reminder';
  static const String _channelName = 'Mood reminders';
  static const String _channelDescription =
      'Daily reminder to check in with your mood.';

  /// Initialises the plugin + the timezone database. Call once
  /// from main() before runApp; never throws.
  static Future<void> initialize() async {
    if (_initialized) return;
    try {
      tz.initializeTimeZones();
      try {
        final String localZone = await FlutterTimezone.getLocalTimezone();
        tz.setLocalLocation(tz.getLocation(localZone));
      } catch (_) {
        // Unknown zone: tz.local falls back to UTC. The reminder
        // still fires daily, just possibly at the UTC hour.
      }
      const AndroidInitializationSettings androidSettings =
          AndroidInitializationSettings('@mipmap/ic_launcher');
      const DarwinInitializationSettings iosSettings =
          DarwinInitializationSettings(
        requestAlertPermission: false,
        requestBadgePermission: false,
        requestSoundPermission: false,
      );
      await _plugin.initialize(
        const InitializationSettings(
          android: androidSettings,
          iOS: iosSettings,
        ),
      );
      _initialized = true;
    } catch (_) {
      // Notifications unavailable on this platform (e.g. web):
      // the app runs without reminders.
      _initialized = false;
    }
  }

  /// Asks the OS for the notification permission (Android 13+ /
  /// iOS). Returns true when notifications may be shown. Never
  /// throws — a failure reads as "not granted".
  static Future<bool> requestPermission() async {
    try {
      final AndroidFlutterLocalNotificationsPlugin? android =
          _plugin.resolvePlatformSpecificImplementation<
              AndroidFlutterLocalNotificationsPlugin>();
      if (android != null) {
        final bool? granted =
            await android.requestNotificationsPermission();
        return granted ?? false;
      }
      final IOSFlutterLocalNotificationsPlugin? ios =
          _plugin.resolvePlatformSpecificImplementation<
              IOSFlutterLocalNotificationsPlugin>();
      if (ios != null) {
        final bool? granted = await ios.requestPermissions(
          alert: true,
          badge: true,
          sound: true,
        );
        return granted ?? false;
      }
      // Platforms without a runtime permission step (older
      // Android, macOS): the schedule call itself is the test.
      return true;
    } catch (_) {
      return false;
    }
  }

  /// Schedules the daily reminder at [time] (local time). Any
  /// previous daily reminder is replaced. Returns true when the
  /// schedule call succeeded. Never throws.
  static Future<bool> scheduleDaily(TimeOfDay time) async {
    try {
      if (!_initialized) await initialize();
      final tz.TZDateTime now = tz.TZDateTime.now(tz.local);
      tz.TZDateTime scheduled = tz.TZDateTime(
        tz.local,
        now.year,
        now.month,
        now.day,
        time.hour,
        time.minute,
      );
      if (scheduled.isBefore(now)) {
        scheduled = scheduled.add(const Duration(days: 1));
      }
      await _plugin.zonedSchedule(
        notificationId,
        'How are you feeling?',
        'Take a quiet moment — open Mood Weather and let your '
        'mood paint the sky.',
        scheduled,
        const NotificationDetails(
          android: AndroidNotificationDetails(
            _channelId,
            _channelName,
            channelDescription: _channelDescription,
            importance: Importance.defaultImportance,
            priority: Priority.defaultPriority,
          ),
          iOS: DarwinNotificationDetails(),
        ),
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        matchDateTimeComponents: DateTimeComponents.time,
      );
      return true;
    } catch (_) {
      return false;
    }
  }

  /// Cancels the daily reminder. Never throws.
  static Future<void> cancel() async {
    try {
      await _plugin.cancel(notificationId);
    } catch (_) {
      // Nothing scheduled, or notifications unavailable.
    }
  }
}

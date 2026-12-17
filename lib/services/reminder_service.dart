import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:material_ui/material_ui.dart';
import 'package:timezone/data/latest_all.dart' as tz;
import 'package:timezone/timezone.dart' as tz;

import 'weather_service.dart';

/// Daily mood reminder (v1.0.0 — Settings).
///
/// A REAL daily local notification, scheduled on-device with
/// flutter_local_notifications: every day at the time picked in
/// Settings the phone shows a check-in — tapping it opens
/// the Mood Log entry sheet (v1.11.0).
/// No server, no account, nothing leaves the device.
///
/// v1.6.0 — weather-aware copy: the title + body are composed from
/// the latest known weather ([WeatherSnapshot]) AT SCHEDULE TIME
/// (see [composeReminder]). A scheduled notification cannot run
/// code when it fires on Android without a background service, so
/// the copy can never read live weather at the moment it fires —
/// instead the shell re-composes + re-schedules on every app launch
/// (once live weather loads) and whenever the reminder time
/// changes, so the message always tracks the recent sky. When no
/// weather was ever loaded, the plain generic copy is used — the
/// weather is never faked.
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

  /// Android-only bridge to the system notification settings
  /// for this app (v1.12.0), implemented in MainActivity. Used
  /// when permission was denied once and Android will not show
  /// the runtime dialog again.
  static const MethodChannel _settingsChannel = MethodChannel(
    'dev.kodrift.mood_weather_app/app_settings',
  );

  /// True where the setup sheet / Settings can meaningfully ask
  /// for notification permission. Web has no local-notification
  /// implementation in this app, so it is never prompted there.
  static bool get isSupported =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS);

  /// True where [openAppSettings] can take the user straight to
  /// this app's notification settings (Android).
  static bool get canOpenAppSettings =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  /// One notification id for the daily reminder. Re-scheduling
  /// with the same id replaces the previous daily slot.
  static const int notificationId = 0;

  static const String _channelId = 'mood_reminder';
  static const String _channelName = 'Mood reminders';
  static const String _channelDescription =
      'Daily reminder to check in with your mood.';

  /// Payload carried by the daily reminder (v1.11.0): tapping
  /// the notification opens the app straight into the Mood Log
  /// entry sheet instead of just landing on Home.
  static const String payloadOpenLog = 'mood_log';

  /// Payload carried by friend notifications (v1.20.0): tapping
  /// one opens the Friends tab.
  static const String payloadOpenFriends = 'friends';

  static const String _friendChannelId = 'friend_updates';
  static const String _friendChannelName = 'Friend updates';
  static const String _friendChannelDescription =
      'Friend requests and friends\' mood changes.';

  /// Set by the app shell while mounted: called when the user
  /// taps a friend notification. Null before the shell exists —
  /// the tap is remembered in [_pendingFriendsTap] instead.
  static void Function()? onFriendsTapRequested;

  static bool _pendingFriendsTap = false;

  static bool consumePendingFriendsTap() {
    final bool pending = _pendingFriendsTap;
    _pendingFriendsTap = false;
    return pending;
  }

  /// Set by the app shell while it is mounted: called when the
  /// user taps the reminder notification. Null before the shell
  /// exists (cold start, login gate, onboarding, app lock) —
  /// the tap is then remembered in [_pendingLogTap] and the
  /// shell consumes it once it mounts, so the sheet opens only
  /// after unlock / sign-in, never behind them.
  static void Function()? onLogTapRequested;

  static bool _pendingLogTap = false;

  /// True once when a reminder tap arrived before the shell
  /// could handle it. Consuming clears it.
  static bool consumePendingLogTap() {
    final bool pending = _pendingLogTap;
    _pendingLogTap = false;
    return pending;
  }

  static void _handleNotificationResponse(NotificationResponse response) {
    if (response.payload == payloadOpenFriends) {
      final void Function()? handler = onFriendsTapRequested;
      if (handler != null) {
        handler();
      } else {
        _pendingFriendsTap = true;
      }
      return;
    }
    if (response.payload != payloadOpenLog) return;
    final void Function()? handler = onLogTapRequested;
    if (handler != null) {
      handler();
    } else {
      _pendingLogTap = true;
    }
  }

  /// Shows a friend notification NOW (v1.20.0) — used when a
  /// Realtime notification arrives while the app is open. Only
  /// shows when notification permission is ALREADY granted; it
  /// never prompts. Push while the app is fully closed needs
  /// Firebase (later step). Never throws.
  static Future<void> showFriendNotification({
    required int id,
    required String title,
    required String body,
  }) async {
    if (!isSupported) return;
    try {
      if (!await hasPermission()) return;
      if (!_initialized) await initialize();
      await _plugin.show(
        id,
        title,
        body,
        const NotificationDetails(
          android: AndroidNotificationDetails(
            _friendChannelId,
            _friendChannelName,
            channelDescription: _friendChannelDescription,
            importance: Importance.defaultImportance,
            priority: Priority.defaultPriority,
          ),
          iOS: DarwinNotificationDetails(),
        ),
        payload: payloadOpenFriends,
      );
    } catch (_) {
      // Best-effort only; the in-app list still has it.
    }
  }

  /// Composes the reminder's title + body from the latest known
  /// weather at schedule time (v1.6.0). [snapshot] is the last
  /// live snapshot the app loaded (or null when none was ever
  /// loaded — then the plain generic copy is used). [time] is the
  /// reminder time, used only for the morning / afternoon /
  /// evening / night wording.
  ///
  /// Pure function, no platform calls — safe to unit-test and to
  /// call from anywhere that re-schedules the reminder.
  static ({String title, String body}) composeReminder(
    WeatherSnapshot? snapshot,
    TimeOfDay time,
  ) {
    const String fallbackTitle = 'How are you feeling?';
    const String fallbackBody =
        'Take a quiet moment — open Mood '
        'Weather and let your mood paint the sky.';
    if (snapshot == null || !snapshot.isLive) {
      return (title: fallbackTitle, body: fallbackBody);
    }
    final String city = snapshot.city.trim().isEmpty
        ? 'your city'
        : snapshot.city.trim();
    final String part;
    final int hour = time.hour;
    if (hour >= 5 && hour < 12) {
      part = 'morning';
    } else if (hour >= 12 && hour < 17) {
      part = 'afternoon';
    } else if (hour >= 17 && hour < 22) {
      part = 'evening';
    } else {
      part = 'night';
    }
    final WeatherCondition cond = snapshot.condition;
    final bool night = !snapshot.isDay;
    switch (cond) {
      case WeatherCondition.rain:
      case WeatherCondition.heavyRain:
        return (
          title: 'Rainy $part in $city 🌧️',
          body: 'Take 10 seconds to log how you’re feeling.',
        );
      case WeatherCondition.drizzle:
        return (
          title: 'Drizzly $part in $city 🌦️',
          body: 'Take 10 seconds to log how you’re feeling.',
        );
      case WeatherCondition.thunderstorm:
        return (
          title: 'Stormy $part in $city ⛈️',
          body:
              'Take shelter in a quiet moment — log how you’re '
              'feeling.',
        );
      case WeatherCondition.snow:
        return (
          title: 'Snowy $part in $city ❄️',
          body: 'Take a quiet moment to log how you’re feeling.',
        );
      case WeatherCondition.fog:
        return (
          title: 'Foggy $part in $city 🌫️',
          body: 'Take a quiet moment to log how you’re feeling.',
        );
      case WeatherCondition.cloudy:
      case WeatherCondition.overcast:
        return (
          title: 'Grey skies over $city ☁️',
          body:
              'Check in with your inner weather — log how '
              'you’re feeling.',
        );
      case WeatherCondition.partlyCloudy:
        return (
          title: 'Soft clouds over $city ⛅',
          body: 'Take a quiet moment — how are you feeling?',
        );
      case WeatherCondition.clear:
        if (night) {
          return (
            title: 'Calm night in $city 🌙',
            body: 'Reflect on your day in Mood Weather.',
          );
        }
        return (
          title: 'Golden $part in $city ☀️',
          body: 'Set your mood for today — how are you feeling?',
        );
    }
  }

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
        // v1.11.0 — tapping the reminder opens the Mood Log
        // entry sheet (see [payloadOpenLog]).
        onDidReceiveNotificationResponse: _handleNotificationResponse,
      );
      _initialized = true;
      // Cold start: the app was launched by tapping the
      // reminder. Remember it — the shell opens the entry
      // sheet once it mounts (after app lock / login gate).
      try {
        final NotificationAppLaunchDetails? launch = await _plugin
            .getNotificationAppLaunchDetails();
        if (launch != null && launch.didNotificationLaunchApp) {
          if (launch.notificationResponse?.payload == payloadOpenLog) {
            _pendingLogTap = true;
          } else if (launch.notificationResponse?.payload ==
              payloadOpenFriends) {
            _pendingFriendsTap = true;
          }
        }
      } catch (_) {
        // Launch details unavailable: the app just opens normally.
      }
    } catch (_) {
      // Notifications unavailable on this platform (e.g. web):
      // the app runs without reminders.
      _initialized = false;
    }
  }

  /// Whether notification permission is ALREADY granted
  /// (v1.12.0), without showing a prompt. The first-run setup
  /// sheet uses this to seed itself silently for existing users
  /// who already allowed notifications. Never throws.
  static Future<bool> hasPermission() async {
    if (!isSupported) return false;
    try {
      if (!_initialized) await initialize();
      final AndroidFlutterLocalNotificationsPlugin? android = _plugin
          .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin
          >();
      if (android != null) {
        return await android.areNotificationsEnabled() ?? false;
      }
      final IOSFlutterLocalNotificationsPlugin? ios = _plugin
          .resolvePlatformSpecificImplementation<
            IOSFlutterLocalNotificationsPlugin
          >();
      if (ios != null) {
        final NotificationsEnabledOptions? options = await ios
            .checkPermissions();
        return options != null && (options.isEnabled || options.isAlertEnabled);
      }
      return false;
    } catch (_) {
      return false;
    }
  }

  /// Opens this app's system notification settings (Android,
  /// v1.12.0) — the recovery path after a denial, when Android
  /// will not show the runtime permission dialog again. Returns
  /// false when unsupported or the intent could not be opened;
  /// the caller then shows manual instructions. Never throws.
  static Future<bool> openAppSettings() async {
    if (!canOpenAppSettings) return false;
    try {
      return await _settingsChannel.invokeMethod<bool>(
            'openNotificationSettings',
          ) ??
          false;
    } catch (_) {
      return false;
    }
  }

  /// Asks the OS for the notification permission (Android 13+ /
  /// iOS). Returns true when notifications may be shown. Never
  /// throws — a failure reads as "not granted".
  static Future<bool> requestPermission() async {
    try {
      final AndroidFlutterLocalNotificationsPlugin? android = _plugin
          .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin
          >();
      if (android != null) {
        final bool? granted = await android.requestNotificationsPermission();
        return granted ?? false;
      }
      final IOSFlutterLocalNotificationsPlugin? ios = _plugin
          .resolvePlatformSpecificImplementation<
            IOSFlutterLocalNotificationsPlugin
          >();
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
  /// previous daily reminder is replaced. The title + body are
  /// composed from [snapshot] — the latest known live weather —
  /// at schedule time (v1.6.0, see [composeReminder]); pass null
  /// when no weather was ever loaded and the generic copy is used.
  /// Returns true when the schedule call succeeded. Never throws.
  static Future<bool> scheduleDaily(
    TimeOfDay time, {
    WeatherSnapshot? snapshot,
  }) async {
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
      final ({String title, String body}) copy = composeReminder(
        snapshot,
        time,
      );
      await _plugin.zonedSchedule(
        notificationId,
        copy.title,
        copy.body,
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
        // v1.11.0 — tap opens the Mood Log entry sheet.
        payload: payloadOpenLog,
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

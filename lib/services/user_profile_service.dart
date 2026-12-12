import 'dart:convert';

import 'package:hive/hive.dart';

import 'weather_service.dart';

/// Music vs Tilawat choice for background audio (v2).
enum AudioChoice {
  music,
  tilawat;

  String get id => name;

  static AudioChoice fromId(String? id) {
    if (id == 'tilawat') return AudioChoice.tilawat;
    return AudioChoice.music;
  }

  String get label {
    switch (this) {
      case AudioChoice.music:
        return 'Music';
      case AudioChoice.tilawat:
        return 'Tilawat';
    }
  }
}

/// Temperature unit for every temperature shown in the app
/// (v1.0.0 — Settings). Stored in Hive; the Weather tab and the
/// Home weather pill convert from the stored Celsius values at
/// display time only — the live data itself stays Celsius, and
/// the weather→mood mapping still uses the Celsius thresholds.
enum TemperatureUnit {
  celsius,
  fahrenheit;

  static TemperatureUnit fromId(String? id) {
    if (id == 'fahrenheit') return TemperatureUnit.fahrenheit;
    return TemperatureUnit.celsius;
  }

  String get id => name;

  /// Converts a Celsius value to this unit.
  double convert(double celsius) =>
      this == TemperatureUnit.fahrenheit ? celsius * 9 / 5 + 32 : celsius;

  /// Display text for a Celsius value, e.g. "24°" / "75°".
  String format(double celsius) => '${convert(celsius).round()}°';

  String get label => this == TemperatureUnit.fahrenheit ? '°F' : '°C';
}

/// Which phone screen(s) Wallpaper Sync writes to (v1.10.0).
/// Maps to Android WallpaperManager FLAG_SYSTEM (home),
/// FLAG_LOCK (lock), or both flags together.
enum WallpaperTarget {
  home,
  lock,
  both;

  String get id => name;

  static WallpaperTarget fromId(String? id) {
    if (id == 'home') return WallpaperTarget.home;
    if (id == 'lock') return WallpaperTarget.lock;
    return WallpaperTarget.both;
  }

  String get label {
    switch (this) {
      case WallpaperTarget.home:
        return 'Home';
      case WallpaperTarget.lock:
        return 'Lock';
      case WallpaperTarget.both:
        return 'Both';
    }
  }
}

/// How long after backgrounding App Lock re-engages (v1.15.0).
/// Cold start always locks; this only governs returning from the
/// background while the process is still alive.
enum AppLockAfter {
  immediately,
  seconds30,
  minutes5,
  minutes30;

  String get id => name;

  static AppLockAfter fromId(String? id) {
    for (final AppLockAfter value in AppLockAfter.values) {
      if (value.name == id) return value;
    }
    return AppLockAfter.immediately;
  }

  Duration get duration {
    switch (this) {
      case AppLockAfter.immediately:
        return Duration.zero;
      case AppLockAfter.seconds30:
        return const Duration(seconds: 30);
      case AppLockAfter.minutes5:
        return const Duration(minutes: 5);
      case AppLockAfter.minutes30:
        return const Duration(minutes: 30);
    }
  }

  String get label {
    switch (this) {
      case AppLockAfter.immediately:
        return 'Immediately';
      case AppLockAfter.seconds30:
        return '30 sec';
      case AppLockAfter.minutes5:
        return '5 min';
      case AppLockAfter.minutes30:
        return '30 min';
    }
  }
}

/// App Lock unlock-method choices (v1.15.0).
///
/// Android reality: the system prompt does not let an app allow
/// fingerprint without face (or face without fingerprint). These
/// toggles therefore map honestly to the two controls Android
/// does offer — biometrics allowed at all, and device
/// PIN/pattern/password fallback allowed ([deviceCredential]).
/// If either biometric toggle is on, Android may offer any
/// enrolled biometric; Settings says so plainly.
class AppLockOptions {
  const AppLockOptions({
    this.fingerprint = true,
    this.face = true,
    this.deviceCredential = true,
    this.lockAfter = AppLockAfter.immediately,
  });

  final bool fingerprint;
  final bool face;

  /// Device PIN / pattern / password fallback.
  final bool deviceCredential;
  final AppLockAfter lockAfter;

  int get enabledMethodCount =>
      (fingerprint ? 1 : 0) + (face ? 1 : 0) + (deviceCredential ? 1 : 0);

  bool get anyBiometric => fingerprint || face;

  /// True only when PIN/pattern is off and a biometric method is
  /// on — the one case mapped to local_auth `biometricOnly: true`.
  /// An invalid all-off state falls back to allowing the device
  /// credential so the user can never be locked out by bad data.
  bool get biometricOnly => !deviceCredential && anyBiometric;

  AppLockOptions copyWith({
    bool? fingerprint,
    bool? face,
    bool? deviceCredential,
    AppLockAfter? lockAfter,
  }) {
    return AppLockOptions(
      fingerprint: fingerprint ?? this.fingerprint,
      face: face ?? this.face,
      deviceCredential: deviceCredential ?? this.deviceCredential,
      lockAfter: lockAfter ?? this.lockAfter,
    );
  }
}

/// The user's profile, collected once in onboarding (v2) and stored
/// locally with Hive. Everything is a plain String in one box, so no
/// TypeAdapter is needed. Onboarding answers are kept so Settings can
/// show them back; they do not change app behaviour beyond the
/// greeting and the default city / audio choice.
class UserProfileService {
  UserProfileService(this._box);

  final Box<String> _box;

  static const String boxName = 'user_profile';

  static const String _kName = 'name';
  static const String _kQ1 = 'q1';
  static const String _kQ2 = 'q2';
  static const String _kQ3 = 'q3';
  static const String _kCityName = 'cityName';
  static const String _kCityLat = 'cityLat';
  static const String _kCityLng = 'cityLng';
  static const String _kAudioChoice = 'audioChoice';
  static const String _kAmbientMuted = 'ambientMuted';
  static const String _kOnboardingDone = 'onboardingDone';

  /// Per-account onboarding (v1.8.0): JSON list of Supabase user
  /// ids that have completed onboarding on this device. A brand
  /// new account (email sign-up or first Google sign-in) is not
  /// in the list, so it sees onboarding even when a previous
  /// account or guest already did it here; the same account
  /// never repeats it. The device flag above still governs the
  /// guest flow, exactly as before.
  static const String _kOnboardingDoneUserIds = 'onboardingDoneUserIds';

  /// One-time migration marker (v1.8.0): on the first launch
  /// with per-account onboarding, a restored signed-in session
  /// on a device where onboarding was already done is seeded
  /// into the list above, so existing users are not sent through
  /// onboarding again by the update. Runs once, ever.
  static const String _kOnboardingPerAccountMigrated =
      'onboardingPerAccountMigrated';

  /// Weather tab (v4.14): an optional WeatherAPI.com key pasted in
  /// Settings. Empty means "no key" — the app runs on free
  /// Open-Meteo. The key lives ONLY in this local Hive box, never
  /// in the repo and never in code.
  static const String _kWeatherApiKey = 'weatherApiKey';

  /// Weather tab (v4.14): saved / recent cities, stored as one JSON
  /// array of [CityResult] objects, most-recent first (max 6).
  static const String _kWeatherSavedCities = 'weatherSavedCities';

  /// Weather tab (v4.14): the last city opened on the Weather tab,
  /// stored as one JSON [CityResult]. Empty when none was picked
  /// yet — the tab then opens on Kharian.
  static const String _kWeatherLastCity = 'weatherLastCity';

  /// Temperature unit (v1.0.0 — Settings): 'celsius' (default) or
  /// 'fahrenheit'. Read by the shell and passed to the Weather tab
  /// and the Home weather pill.
  static const String _kTemperatureUnit = 'temperatureUnit';

  /// Ambient soundscape volume (v1.0.0 — Settings): 0.0–1.0,
  /// stored as a string. Defaults to the service's target volume
  /// (0.35) when nothing was saved yet.
  static const String _kAmbientVolume = 'ambientVolume';

  /// Daily mood reminder (v1.0.0 — Settings): 'true' when the
  /// daily local notification is scheduled.
  static const String _kReminderEnabled = 'reminderEnabled';

  /// Daily mood reminder time (v1.0.0 — Settings): 'HH:mm'
  /// 24-hour, e.g. '20:30'. Defaults to 8:30 PM.
  static const String _kReminderTime = 'reminderTime';

  /// App Lock (v1.6.0 — Settings): 'true' when the biometric /
  /// device-PIN lock screen is on. Off by default.
  static const String _kAppLockEnabled = 'appLockEnabled';

  /// App Lock options (v1.15.0): unlock methods + lock-after
  /// timing. Unset means the pre-v1.15.0 behaviour — every method
  /// allowed, lock immediately on backgrounding.
  static const String _kAppLockFingerprint = 'appLockFingerprint';
  static const String _kAppLockFace = 'appLockFace';
  static const String _kAppLockDeviceCredential = 'appLockDeviceCredential';
  static const String _kAppLockAfter = 'appLockAfter';

  /// Tilawat/Calm Music prefix pre-warm completed once (v1.15.0).
  /// The cache files are still checked every launch, so an OS
  /// cache clear quietly re-warms even with this flag set.
  static const String _kAudioPrefixPrewarmDone = 'audioPrefixPrewarmDone';

  /// Last known live weather (v1.6.0): one JSON [WeatherSnapshot],
  /// written whenever the shell loads live weather. The daily
  /// reminder is composed from this at schedule time — a
  /// scheduled notification cannot fetch live weather when it
  /// fires, so the copy tracks the latest known sky instead.
  static const String _kLastReminderWeather = 'reminderLastWeather';

  /// Quick feature tour (v1.9.0): 'true' once the spotlight
  /// walkthrough has been completed or skipped. New users see it
  /// once, right after onboarding; it never reappears on its own
  /// after that — Settings → Replay App Guide runs it on demand.
  static const String _kAppTourSeen = 'appTourSeen';

  /// One-time tour seeding marker (v1.9.0): on the first launch
  /// with the tour, a device where onboarding was already done
  /// belongs to an existing user — the tour is seeded as seen so
  /// the update does not ambush them with a walkthrough for an
  /// app they already know. Runs once, ever (same pattern as the
  /// v1.8.0 per-account onboarding seeding).
  static const String _kAppTourSeeded = 'appTourSeeded';

  /// Hold-to-admire hint (v1.9.0): 'true' once the user has
  /// successfully press-and-held the eye icon to hide the UI.
  /// After that the 10-second hint pill never shows again,
  /// in any session — they have found the feature.
  static const String _kHoldHintDone = 'holdHintDone';

  /// Wallpaper Sync (v1.10.0): 'true' when changing mood also
  /// sets that mood's background artwork as the phone wallpaper.
  /// ON by default since v1.11.0 (his order): an unset value
  /// means on; only an explicitly stored 'false' turns it off.
  static const String _kWallpaperSyncEnabled = 'wallpaperSyncEnabled';

  /// Wallpaper Sync target (v1.10.0): 'home', 'lock' or 'both'
  /// (default). See [WallpaperTarget].
  static const String _kWallpaperTarget = 'wallpaperTarget';

  /// First-run setup prompts (v1.12.0): one persisted outcome
  /// per item, so the setup sheet is shown once and never nags.
  /// Empty means "not asked yet". Notifications store 'granted'
  /// or 'skipped'; the widget stores 'asked', 'pinned' or
  /// 'skipped'; wallpaper and city store 'chosen' or 'skipped'.
  /// Unsupported items are seeded 'skipped' by the shell, and an
  /// already-granted permission / already-pinned widget is seeded
  /// from the real device state instead of being asked again.
  static const String _kSetupNotificationsPrompt = 'setupNotificationsPrompt';
  static const String _kSetupWidgetPrompt = 'setupWidgetPrompt';
  static const String _kSetupWallpaperPrompt = 'setupWallpaperPrompt';
  static const String _kSetupCityPrompt = 'setupCityPrompt';

  static Future<UserProfileService> open() async {
    return UserProfileService(await Hive.openBox<String>(boxName));
  }

  /// True once onboarding has been completed. False on first launch.
  bool get onboardingDone => _box.get(_kOnboardingDone) == 'true';

  Future<void> setOnboardingDone(bool done) async {
    await _box.put(_kOnboardingDone, done ? 'true' : 'false');
  }

  /// Re-run onboarding: clears the flag only (answers stay until the
  /// user saves new ones).
  Future<void> resetOnboarding() async {
    await setOnboardingDone(false);
  }

  /// Supabase user ids that completed onboarding on this device
  /// (v1.8.0). A corrupt entry reads as empty, never a crash.
  Set<String> get onboardingDoneUserIds {
    final String raw = _box.get(_kOnboardingDoneUserIds) ?? '';
    if (raw.isEmpty) return <String>{};
    try {
      final List<dynamic> list = jsonDecode(raw) as List<dynamic>;
      return list.whereType<String>().toSet();
    } catch (_) {
      return <String>{};
    }
  }

  /// True when [userId] already completed onboarding here — a
  /// returning account skips it, a new account sees it (v1.8.0).
  bool onboardingDoneForUser(String userId) =>
      onboardingDoneUserIds.contains(userId);

  Future<void> markOnboardingDoneForUser(String userId) async {
    final Set<String> ids = onboardingDoneUserIds..add(userId);
    await _box.put(_kOnboardingDoneUserIds, jsonEncode(ids.toList()));
  }

  Future<void> clearOnboardingDoneForUser(String userId) async {
    final Set<String> ids = onboardingDoneUserIds..remove(userId);
    await _box.put(_kOnboardingDoneUserIds, jsonEncode(ids.toList()));
  }

  /// True once the one-time per-account seeding has run (v1.8.0).
  bool get onboardingPerAccountMigrated =>
      _box.get(_kOnboardingPerAccountMigrated) == 'true';

  Future<void> setOnboardingPerAccountMigrated() async {
    await _box.put(_kOnboardingPerAccountMigrated, 'true');
  }

  String get name => _box.get(_kName) ?? '';

  Future<void> setName(String name) async {
    await _box.put(_kName, name.trim());
  }

  String get q1 => _box.get(_kQ1) ?? '';

  String get q2 => _box.get(_kQ2) ?? '';

  String get q3 => _box.get(_kQ3) ?? '';

  Future<void> setAnswers({
    required String q1,
    required String q2,
    required String q3,
  }) async {
    await _box.put(_kQ1, q1);
    await _box.put(_kQ2, q2);
    await _box.put(_kQ3, q3);
  }

  /// The onboarding city name, or '' when none was picked.
  String get cityName => _box.get(_kCityName) ?? '';

  double? get cityLatitude {
    final v = _box.get(_kCityLat);
    return v == null ? null : double.tryParse(v);
  }

  double? get cityLongitude {
    final v = _box.get(_kCityLng);
    return v == null ? null : double.tryParse(v);
  }

  Future<void> setCity({
    required String name,
    double? latitude,
    double? longitude,
  }) async {
    await _box.put(_kCityName, name);
    if (latitude == null || longitude == null) {
      await _box.delete(_kCityLat);
      await _box.delete(_kCityLng);
    } else {
      await _box.put(_kCityLat, latitude.toString());
      await _box.put(_kCityLng, longitude.toString());
    }
  }

  AudioChoice get audioChoice => AudioChoice.fromId(_box.get(_kAudioChoice));

  Future<void> setAudioChoice(AudioChoice choice) async {
    await _box.put(_kAudioChoice, choice.id);
  }

  /// Ambient soundscapes muted (v4.10). False by default: the
  /// ambient bed plays when the app opens; the AppBar toggle
  /// flips this and it persists across launches.
  bool get ambientMuted => _box.get(_kAmbientMuted) == 'true';

  Future<void> setAmbientMuted(bool muted) async {
    await _box.put(_kAmbientMuted, muted ? 'true' : 'false');
  }

  /// Weather tab API key (v4.14) — the WeatherAPI.com key pasted in
  /// Settings, or '' when none was saved. Never leaves this device.
  String get weatherApiKey => _box.get(_kWeatherApiKey) ?? '';

  Future<void> setWeatherApiKey(String key) async {
    await _box.put(_kWeatherApiKey, key.trim());
  }

  /// Weather tab saved / recent cities (v4.14), most-recent first.
  /// A corrupt or foreign entry is dropped, never a crash.
  List<CityResult> get weatherSavedCities {
    final String raw = _box.get(_kWeatherSavedCities) ?? '';
    if (raw.isEmpty) return <CityResult>[];
    try {
      final List<dynamic> list = jsonDecode(raw) as List<dynamic>;
      return list
          .map((dynamic e) {
            try {
              return CityResult.fromJson(e as Map<String, dynamic>);
            } catch (_) {
              return null;
            }
          })
          .whereType<CityResult>()
          .toList();
    } catch (_) {
      return <CityResult>[];
    }
  }

  Future<void> setWeatherSavedCities(List<CityResult> cities) async {
    final String raw = jsonEncode(
      cities.map((CityResult c) => c.toJson()).toList(),
    );
    await _box.put(_kWeatherSavedCities, raw);
  }

  /// Adds a city to the Weather tab recents (v4.14): most-recent
  /// first, de-duplicated by name + coordinates, capped at 6.
  Future<void> addWeatherSavedCity(CityResult city) async {
    final List<CityResult> cities = weatherSavedCities
        .where(
          (CityResult c) =>
              !(c.name == city.name &&
                  c.latitude == city.latitude &&
                  c.longitude == city.longitude),
        )
        .toList();
    cities.insert(0, city);
    await setWeatherSavedCities(cities.take(6).toList());
  }

  /// Weather tab last-opened city (v4.14), or null when none was
  /// picked yet — the tab then opens on Kharian.
  CityResult? get weatherLastCity {
    final String raw = _box.get(_kWeatherLastCity) ?? '';
    if (raw.isEmpty) return null;
    try {
      return CityResult.fromJson(jsonDecode(raw) as Map<String, dynamic>);
    } catch (_) {
      return null;
    }
  }

  Future<void> setWeatherLastCity(CityResult city) async {
    await _box.put(_kWeatherLastCity, jsonEncode(city.toJson()));
  }

  /// Temperature unit (v1.0.0 — Settings). Celsius by default.
  TemperatureUnit get temperatureUnit =>
      TemperatureUnit.fromId(_box.get(_kTemperatureUnit));

  Future<void> setTemperatureUnit(TemperatureUnit unit) async {
    await _box.put(_kTemperatureUnit, unit.id);
  }

  /// Ambient soundscape volume (v1.0.0 — Settings), 0.0–1.0.
  /// Defaults to 0.35 (the service's target volume).
  double get ambientVolume {
    final double? v = double.tryParse(_box.get(_kAmbientVolume) ?? '');
    if (v == null) return 0.35;
    return v.clamp(0.0, 1.0);
  }

  Future<void> setAmbientVolume(double volume) async {
    await _box.put(_kAmbientVolume, volume.clamp(0.0, 1.0).toStringAsFixed(2));
  }

  /// Daily mood reminder enabled (v1.0.0 — Settings). Off by
  /// default; enabling also needs the OS notification permission.
  bool get reminderEnabled => _box.get(_kReminderEnabled) == 'true';

  Future<void> setReminderEnabled(bool enabled) async {
    await _box.put(_kReminderEnabled, enabled ? 'true' : 'false');
  }

  /// Daily mood reminder time (v1.0.0 — Settings) as (hour,
  /// minute), 24-hour. Defaults to 20:30 (8:30 PM).
  (int, int) get reminderTime {
    final String raw = _box.get(_kReminderTime) ?? '';
    final List<String> parts = raw.split(':');
    if (parts.length == 2) {
      final int? h = int.tryParse(parts[0]);
      final int? m = int.tryParse(parts[1]);
      if (h != null && m != null && h >= 0 && h < 24 && m >= 0 && m < 60) {
        return (h, m);
      }
    }
    return (20, 30);
  }

  Future<void> setReminderTime(int hour, int minute) async {
    await _box.put(
      _kReminderTime,
      '${hour.toString().padLeft(2, '0')}:'
      '${minute.toString().padLeft(2, '0')}',
    );
  }

  /// App Lock enabled (v1.6.0 — Settings). Off by default; the
  /// toggle only ever turns on after a successful auth.
  bool get appLockEnabled => _box.get(_kAppLockEnabled) == 'true';

  Future<void> setAppLockEnabled(bool enabled) async {
    await _box.put(_kAppLockEnabled, enabled ? 'true' : 'false');
  }

  /// App Lock options (v1.15.0). Defaults preserve the old
  /// behaviour exactly until the user changes something.
  AppLockOptions get appLockOptions => AppLockOptions(
    fingerprint: _box.get(_kAppLockFingerprint) != 'false',
    face: _box.get(_kAppLockFace) != 'false',
    deviceCredential: _box.get(_kAppLockDeviceCredential) != 'false',
    lockAfter: AppLockAfter.fromId(_box.get(_kAppLockAfter)),
  );

  Future<void> setAppLockOptions(AppLockOptions options) async {
    await _box.put(
      _kAppLockFingerprint,
      options.fingerprint ? 'true' : 'false',
    );
    await _box.put(_kAppLockFace, options.face ? 'true' : 'false');
    await _box.put(
      _kAppLockDeviceCredential,
      options.deviceCredential ? 'true' : 'false',
    );
    await _box.put(_kAppLockAfter, options.lockAfter.id);
  }

  bool get audioPrefixPrewarmDone =>
      _box.get(_kAudioPrefixPrewarmDone) == 'true';

  Future<void> setAudioPrefixPrewarmDone() async {
    await _box.put(_kAudioPrefixPrewarmDone, 'true');
  }

  /// Last known live weather for the weather-aware reminder
  /// (v1.6.0), or null when no live weather has ever been loaded.
  /// Only ever written from a real live fetch.
  WeatherSnapshot? get lastReminderWeather {
    final String raw = _box.get(_kLastReminderWeather) ?? '';
    if (raw.isEmpty) return null;
    try {
      return WeatherSnapshot.fromJson(jsonDecode(raw) as Map<String, dynamic>);
    } catch (_) {
      return null;
    }
  }

  Future<void> setLastReminderWeather(WeatherSnapshot snapshot) async {
    await _box.put(_kLastReminderWeather, jsonEncode(snapshot.toJson()));
  }

  /// Quick feature tour completed or skipped (v1.9.0). False for
  /// a brand-new user until the walkthrough runs once after
  /// onboarding; existing installs are seeded true on update
  /// (see [_kAppTourSeeded]).
  bool get appTourSeen => _box.get(_kAppTourSeen) == 'true';

  Future<void> setAppTourSeen() async {
    await _box.put(_kAppTourSeen, 'true');
  }

  /// True once the one-time tour seeding has run (v1.9.0).
  bool get appTourSeeded => _box.get(_kAppTourSeeded) == 'true';

  Future<void> setAppTourSeeded() async {
    await _box.put(_kAppTourSeeded, 'true');
  }

  /// True once the user has used hold-to-admire (v1.9.0) — the
  /// hint pill then stays away for good.
  bool get holdHintDone => _box.get(_kHoldHintDone) == 'true';

  Future<void> setHoldHintDone() async {
    await _box.put(_kHoldHintDone, 'true');
  }

  /// Wallpaper Sync enabled (v1.10.0, default ON since
  /// v1.11.0). Read fresh on every mood change, so flipping
  /// the Settings toggle takes effect on the very next mood
  /// tap. An explicitly stored OFF is always respected.
  bool get wallpaperSyncEnabled => _box.get(_kWallpaperSyncEnabled) != 'false';

  Future<void> setWallpaperSyncEnabled(bool enabled) async {
    await _box.put(_kWallpaperSyncEnabled, enabled ? 'true' : 'false');
  }

  /// Wallpaper Sync target (v1.10.0). Defaults to both screens.
  WallpaperTarget get wallpaperTarget =>
      WallpaperTarget.fromId(_box.get(_kWallpaperTarget));

  Future<void> setWallpaperTarget(WallpaperTarget target) async {
    await _box.put(_kWallpaperTarget, target.id);
  }

  /// First-run setup outcome for daily reminders (v1.12.0):
  /// '' (not asked), 'granted' or 'skipped'.
  String get setupNotificationsPrompt =>
      _box.get(_kSetupNotificationsPrompt) ?? '';

  Future<void> setSetupNotificationsPrompt(String state) async {
    await _box.put(_kSetupNotificationsPrompt, state);
  }

  /// First-run setup outcome for the home-screen widget
  /// (v1.12.0): '' (not asked), 'asked', 'pinned' or 'skipped'.
  String get setupWidgetPrompt => _box.get(_kSetupWidgetPrompt) ?? '';

  Future<void> setSetupWidgetPrompt(String state) async {
    await _box.put(_kSetupWidgetPrompt, state);
  }

  /// First-run setup outcome for Wallpaper Sync (v1.12.0):
  /// '' (not asked), 'chosen' or 'skipped'.
  String get setupWallpaperPrompt => _box.get(_kSetupWallpaperPrompt) ?? '';

  Future<void> setSetupWallpaperPrompt(String state) async {
    await _box.put(_kSetupWallpaperPrompt, state);
  }

  /// First-run setup outcome for the weather city (v1.12.0):
  /// '' (not asked), 'chosen' or 'skipped'.
  String get setupCityPrompt => _box.get(_kSetupCityPrompt) ?? '';

  Future<void> setSetupCityPrompt(String state) async {
    await _box.put(_kSetupCityPrompt, state);
  }

  /// Time-based greeting for the home screen. [now] is injectable
  /// so tests can pin the hour.
  static String greetingFor(DateTime now, String name) {
    final hour = now.hour;
    final String part;
    if (hour >= 5 && hour < 12) {
      part = 'Good morning';
    } else if (hour >= 12 && hour < 17) {
      part = 'Good afternoon';
    } else if (hour >= 17 && hour < 22) {
      part = 'Good evening';
    } else {
      part = 'Good night';
    }
    final trimmed = name.trim();
    return trimmed.isEmpty ? part : '$part, $trimmed';
  }

  String greeting([DateTime? now]) => greetingFor(now ?? DateTime.now(), name);

  Future<void> close() => _box.close();
}

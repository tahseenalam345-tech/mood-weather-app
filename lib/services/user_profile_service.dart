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

  AudioChoice get audioChoice =>
      AudioChoice.fromId(_box.get(_kAudioChoice));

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
        .where((CityResult c) =>
            !(c.name == city.name &&
                c.latitude == city.latitude &&
                c.longitude == city.longitude))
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
      return CityResult.fromJson(
          jsonDecode(raw) as Map<String, dynamic>);
    } catch (_) {
      return null;
    }
  }

  Future<void> setWeatherLastCity(CityResult city) async {
    await _box.put(_kWeatherLastCity, jsonEncode(city.toJson()));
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

  String greeting([DateTime? now]) =>
      greetingFor(now ?? DateTime.now(), name);

  Future<void> close() => _box.close();
}

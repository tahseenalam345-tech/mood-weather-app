import 'dart:async';
import 'dart:convert';

import 'package:geolocator/geolocator.dart';
import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';

import '../data/pakistani_cities.dart';

/// WMO weather codes from Open-Meteo, grouped into the conditions the
/// chip (and later the hero art) can show.
enum WeatherCondition {
  clear,
  partlyCloudy,
  cloudy,
  overcast,
  fog,
  drizzle,
  rain,
  heavyRain,
  snow,
  thunderstorm;

  /// Maps a WMO weather code (0–99) to a condition.
  static WeatherCondition fromWmoCode(int code) {
    if (code == 0) return WeatherCondition.clear;
    if (code == 1 || code == 2) return WeatherCondition.partlyCloudy;
    if (code == 3) return WeatherCondition.overcast;
    if (code == 45 || code == 48) return WeatherCondition.fog;
    if (code >= 51 && code <= 57) return WeatherCondition.drizzle;
    if (code >= 61 && code <= 67) return WeatherCondition.rain;
    if (code >= 71 && code <= 77) return WeatherCondition.snow;
    if (code >= 80 && code <= 82) return WeatherCondition.heavyRain;
    if (code >= 85 && code <= 86) return WeatherCondition.snow;
    if (code >= 95 && code <= 99) return WeatherCondition.thunderstorm;
    return WeatherCondition.cloudy;
  }

  String get label {
    switch (this) {
      case WeatherCondition.clear:
        return 'Clear';
      case WeatherCondition.partlyCloudy:
        return 'Partly cloudy';
      case WeatherCondition.cloudy:
        return 'Cloudy';
      case WeatherCondition.overcast:
        return 'Overcast';
      case WeatherCondition.fog:
        return 'Foggy';
      case WeatherCondition.drizzle:
        return 'Drizzle';
      case WeatherCondition.rain:
        return 'Rainy';
      case WeatherCondition.heavyRain:
        return 'Heavy rain';
      case WeatherCondition.snow:
        return 'Snowy';
      case WeatherCondition.thunderstorm:
        return 'Stormy';
    }
  }

  IconData get icon {
    switch (this) {
      case WeatherCondition.clear:
        return Icons.wb_sunny;
      case WeatherCondition.partlyCloudy:
        return Icons.wb_cloudy;
      case WeatherCondition.cloudy:
        return Icons.cloud;
      case WeatherCondition.overcast:
        return Icons.cloud_queue;
      case WeatherCondition.fog:
        return Icons.blur_on;
      case WeatherCondition.drizzle:
        return Icons.grain;
      case WeatherCondition.rain:
        return Icons.umbrella;
      case WeatherCondition.heavyRain:
        return Icons.water_drop;
      case WeatherCondition.snow:
        return Icons.ac_unit;
      case WeatherCondition.thunderstorm:
        return Icons.thunderstorm;
    }
  }

  /// Official Meteocons vector icon SVG (v4.14.4, assets/icons/ —
  /// @meteocons/svg-static "fill" style). Clear day -> glowing sun,
  /// clear night -> crescent moon; partly cloudy uses the day/night
  /// variant. No "heavy-rain" file exists in Meteocons, so heavy
  /// rain maps to rain.svg. The wind SVG (wind.svg) has no WMO
  /// condition of its own — it is used for breezy conditions /
  /// the wind tile, not mapped here.
  String iconAsset({required bool isDay}) {
    switch (this) {
      case WeatherCondition.clear:
        return isDay
            ? 'assets/icons/clear-day.svg'
            : 'assets/icons/clear-night.svg';
      case WeatherCondition.partlyCloudy:
        return isDay
            ? 'assets/icons/partly-cloudy-day.svg'
            : 'assets/icons/partly-cloudy-night.svg';
      case WeatherCondition.cloudy:
        return 'assets/icons/cloudy.svg';
      case WeatherCondition.overcast:
        return 'assets/icons/overcast.svg';
      case WeatherCondition.fog:
        return 'assets/icons/fog.svg';
      case WeatherCondition.drizzle:
        return 'assets/icons/drizzle.svg';
      case WeatherCondition.rain:
        return 'assets/icons/rain.svg';
      case WeatherCondition.heavyRain:
        return 'assets/icons/rain.svg';
      case WeatherCondition.snow:
        return 'assets/icons/snow.svg';
      case WeatherCondition.thunderstorm:
        return 'assets/icons/thunderstorms-rain.svg';
    }
  }
}

/// One city from the Open-Meteo Geocoding API.
class CityResult {
  const CityResult({
    required this.name,
    required this.admin1,
    required this.country,
    required this.latitude,
    required this.longitude,
  });

  factory CityResult.fromJson(Map<String, dynamic> json) {
    return CityResult(
      name: (json['name'] as String?) ?? '',
      admin1: (json['admin1'] as String?) ?? '',
      country: (json['country'] as String?) ?? '',
      latitude: (json['latitude'] as num).toDouble(),
      longitude: (json['longitude'] as num).toDouble(),
    );
  }

  final String name;
  final String admin1;
  final String country;
  final double latitude;
  final double longitude;

  String get display => admin1.isEmpty ? name : '$name, $admin1';

  /// JSON round-trip for the Weather tab's saved / recent cities
  /// (v4.14 — stored in Hive as plain strings).
  Map<String, dynamic> toJson() => <String, dynamic>{
        'name': name,
        'admin1': admin1,
        'country': country,
        'latitude': latitude,
        'longitude': longitude,
      };
}

/// Weather data shown in the live-weather chip.
///
/// Phase 3: live Open-Meteo data (free, no API key). A snapshot with
/// [isLive] true always came from the API — the UI shows the LIVE badge
/// only for those, and never presents placeholder numbers as live.
class WeatherSnapshot {
  const WeatherSnapshot({
    required this.temperatureC,
    required this.city,
    required this.condition,
    required this.humidity,
    required this.windKmh,
    required this.isLive,
    this.isDay = true,
  });

  final double temperatureC;
  final String city;
  final WeatherCondition condition;

  /// Relative humidity in percent.
  final int humidity;

  /// Wind speed in km/h.
  final double windKmh;

  /// True only once the snapshot comes from the live Open-Meteo API.
  /// The UI shows no "live" badge while this is false.
  final bool isLive;

  /// True when the snapshot was taken in daylight (v4.14.2 — drives
  /// the sun/moon choice of the premium condition icon). Defaults to
  /// true so older call sites keep compiling.
  final bool isDay;

  String get display => '${temperatureC.round()}° $city';

  String get details =>
      '$humidity% humidity · ${windKmh.round()} km/h wind';

  /// JSON round-trip (v1.6.0): the last live snapshot is stored in
  /// the profile box so the daily reminder can be composed from
  /// the latest known weather at schedule time. Only ever written
  /// from a real live fetch — never faked.
  Map<String, dynamic> toJson() => <String, dynamic>{
        'tempC': temperatureC,
        'city': city,
        'cond': condition.name,
        'hum': humidity,
        'wind': windKmh,
        'isDay': isDay,
        'live': isLive,
      };

  static WeatherSnapshot? fromJson(Map<String, dynamic> json) {
    try {
      WeatherCondition cond = WeatherCondition.clear;
      final String? condName = json['cond'] as String?;
      if (condName != null) {
        try {
          cond = WeatherCondition.values.byName(condName);
        } catch (_) {
          cond = WeatherCondition.clear;
        }
      }
      return WeatherSnapshot(
        temperatureC: (json['tempC'] as num).toDouble(),
        city: (json['city'] as String?) ?? '',
        condition: cond,
        humidity: (json['hum'] as num?)?.toInt() ?? 0,
        windKmh: (json['wind'] as num?)?.toDouble() ?? 0,
        isLive: (json['live'] as bool?) ?? false,
        isDay: (json['isDay'] as bool?) ?? true,
      );
    } catch (_) {
      return null;
    }
  }
}

/// One day of the 7-day forecast (v2 home strip).
class ForecastDay {
  const ForecastDay({
    required this.date,
    required this.condition,
    required this.tempMaxC,
    required this.tempMinC,
  });

  final DateTime date;
  final WeatherCondition condition;
  final double tempMaxC;
  final double tempMinC;
}

/// Thrown when live weather cannot be fetched or parsed. The UI turns
/// this into an honest "unavailable" state instead of fake data.
/// [message] is ALWAYS plain language the user can act on — never
/// a raw exception, status code, or URL (v1.8.0).
class WeatherException implements Exception {
  const WeatherException(this.message);

  final String message;

  @override
  String toString() => 'WeatherException: $message';
}

/// Maps any weather-fetch failure to a plain-language message
/// (v1.8.0). Network failures (host lookup, socket, connection,
/// timeout) get the no-internet line; everything else gets a
/// generic try-again line. The raw error is never shown.
String friendlyWeatherError(Object error) {
  final String raw = error.toString().toLowerCase();
  if (error is TimeoutException ||
      raw.contains('timed out') ||
      raw.contains('timeout')) {
    return 'The weather took too long to load. '
        'Check your connection and try again.';
  }
  if (raw.contains('failed host lookup') ||
      raw.contains('no address associated') ||
      raw.contains('socketexception') ||
      raw.contains('clientexception') ||
      raw.contains('connection') ||
      raw.contains('network')) {
    return 'No internet connection. Check your connection and try again.';
  }
  return 'Could not load the weather right now. Try again.';
}

/// Resolves the device position, or null when location is unavailable,
/// denied or the platform has no location service. Injectable so tests
/// can run without a device.
typedef LocationResolver = Future<Position?> Function();

/// Live weather from Open-Meteo (free, no API key).
///
/// Default city is Kharian (the user's city). Device location is used
/// when the user grants it; the position is named from the built-in
/// Pakistani city list, or shown as "Your location" when no listed
/// city is nearby — a city name is never invented.
class WeatherService {
  WeatherService({http.Client? client, LocationResolver? locationResolver})
      : _client = client ?? http.Client(),
        _locationResolver = locationResolver ?? _defaultLocationResolver;

  static const double kharianLatitude = 32.8161;
  static const double kharianLongitude = 73.8870;
  static const String kharianName = 'Kharian';

  final http.Client _client;
  final LocationResolver _locationResolver;

  /// Live weather for the device position when available, otherwise
  /// the default city (Kharian). Throws [WeatherException] when the
  /// API cannot be reached — the caller shows an unavailable state.
  Future<WeatherSnapshot> currentWeather() async {
    Position? position;
    try {
      position = await _locationResolver();
    } catch (_) {
      // Any resolver failure behaves like "no location".
      position = null;
    }
    if (position != null) {
      final KnownCity? near = nearestKnownCity(
        position.latitude,
        position.longitude,
      );
      final String city = near?.name ?? 'Your location';
      return weatherAt(position.latitude, position.longitude, city);
    }
    return weatherAt(kharianLatitude, kharianLongitude, kharianName);
  }

  /// Live weather for an explicit city/position (city search result or
  /// the default city). Throws [WeatherException] on any failure.
  Future<WeatherSnapshot> weatherAt(
      double latitude, double longitude, String city) async {
    final Uri uri = Uri.https('api.open-meteo.com', '/v1/forecast', <String, String>{
      'latitude': latitude.toStringAsFixed(4),
      'longitude': longitude.toStringAsFixed(4),
      'current':
          'temperature_2m,relative_humidity_2m,weather_code,wind_speed_10m,is_day',
      'timezone': 'auto',
    });

    late final http.Response response;
    try {
      response = await _client.get(uri).timeout(const Duration(seconds: 10));
    } on TimeoutException {
      throw const WeatherException('Live weather timed out.');
    } catch (e) {
      throw WeatherException(friendlyWeatherError(e));
    }
    if (response.statusCode != 200) {
      throw const WeatherException(
          'Could not load the weather right now. Try again.');
    }

    try {
      final Map<String, dynamic> body =
          jsonDecode(response.body) as Map<String, dynamic>;
      final Map<String, dynamic> current =
          body['current'] as Map<String, dynamic>;
      return WeatherSnapshot(
        temperatureC: (current['temperature_2m'] as num).toDouble(),
        city: city,
        condition: WeatherCondition.fromWmoCode(
            (current['weather_code'] as num).toInt()),
        humidity: (current['relative_humidity_2m'] as num).toInt(),
        windKmh: (current['wind_speed_10m'] as num).toDouble(),
        isLive: true,
        isDay: (current['is_day'] as num?)?.toInt() == 1,
      );
    } catch (e) {
      throw WeatherException(friendlyWeatherError(e));
    }
  }

  /// Search Pakistani cities by name (Open-Meteo Geocoding API, free,
  /// no key). Returns at most 8 matches; an empty query returns [].
  /// Throws [WeatherException] when the search cannot be performed.
  Future<List<CityResult>> searchCities(String query) async {
    final String trimmed = query.trim();
    if (trimmed.isEmpty) return <CityResult>[];

    final Uri uri = Uri.https(
        'geocoding-api.open-meteo.com', '/v1/search', <String, String>{
      'name': trimmed,
      'count': '8',
      'language': 'en',
      'format': 'json',
    });

    late final http.Response response;
    try {
      response = await _client.get(uri).timeout(const Duration(seconds: 10));
    } on TimeoutException {
      throw const WeatherException('City search timed out.');
    } catch (e) {
      throw WeatherException(friendlyWeatherError(e));
    }
    if (response.statusCode != 200) {
      throw const WeatherException(
          'Could not load the weather right now. Try again.');
    }

    try {
      final Map<String, dynamic> body =
          jsonDecode(response.body) as Map<String, dynamic>;
      final List<dynamic>? results = body['results'] as List<dynamic>?;
      if (results == null) return <CityResult>[];
      return results
          .map((dynamic e) =>
              CityResult.fromJson(e as Map<String, dynamic>))
          .where((CityResult c) => c.country == 'Pakistan')
          .toList();
    } catch (e) {
      throw WeatherException(friendlyWeatherError(e));
    }
  }

  /// 7-day daily forecast for the home screen strip (v2): date,
  /// condition and high/low temperatures. Throws [WeatherException]
  /// on any failure — the caller hides the strip instead of faking
  /// a forecast.
  Future<List<ForecastDay>> dailyForecast(
      double latitude, double longitude) async {
    final Uri uri = Uri.https('api.open-meteo.com', '/v1/forecast',
        <String, String>{
      'latitude': latitude.toStringAsFixed(4),
      'longitude': longitude.toStringAsFixed(4),
      'daily': 'weather_code,temperature_2m_max,temperature_2m_min',
      'forecast_days': '7',
      'timezone': 'auto',
    });

    late final http.Response response;
    try {
      response = await _client.get(uri).timeout(const Duration(seconds: 10));
    } on TimeoutException {
      throw const WeatherException('Forecast timed out.');
    } catch (e) {
      throw WeatherException(friendlyWeatherError(e));
    }
    if (response.statusCode != 200) {
      throw const WeatherException(
          'Could not load the weather right now. Try again.');
    }

    try {
      final Map<String, dynamic> body =
          jsonDecode(response.body) as Map<String, dynamic>;
      final Map<String, dynamic> daily = body['daily'] as Map<String, dynamic>;
      final List<dynamic> times = daily['time'] as List<dynamic>;
      final List<dynamic> codes = daily['weather_code'] as List<dynamic>;
      final List<dynamic> maxTemps =
          daily['temperature_2m_max'] as List<dynamic>;
      final List<dynamic> minTemps =
          daily['temperature_2m_min'] as List<dynamic>;
      final int count = times.length;
      return List<ForecastDay>.generate(count, (i) {
        return ForecastDay(
          date: DateTime.parse(times[i] as String),
          condition: WeatherCondition.fromWmoCode((codes[i] as num).toInt()),
          tempMaxC: (maxTemps[i] as num).toDouble(),
          tempMinC: (minTemps[i] as num).toDouble(),
        );
      });
    } catch (e) {
      throw WeatherException(friendlyWeatherError(e));
    }
  }

  /// 7-day forecast for the device position when available,
  /// otherwise the default city (Kharian). Mirrors [currentWeather].
  Future<List<ForecastDay>> forecastForCurrent() async {
    Position? position;
    try {
      position = await _locationResolver();
    } catch (_) {
      position = null;
    }
    if (position != null) {
      return dailyForecast(position.latitude, position.longitude);
    }
    return dailyForecast(kharianLatitude, kharianLongitude);
  }

  /// Device position via geolocator. Any failure — service off,
  /// permission denied, timeout, missing plugin — returns null so the
  /// caller falls back to the default city instead of crashing.
  ///
  /// Public so [WeatherApiService] (v4.14) shares the exact same
  /// resolver instead of duplicating the permission flow.
  static Future<Position?> resolveDevicePosition() =>
      _defaultLocationResolver();

  static Future<Position?> _defaultLocationResolver() async {
    try {
      if (!await Geolocator.isLocationServiceEnabled()) return null;
      LocationPermission permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }
      if (permission == LocationPermission.denied ||
          permission == LocationPermission.deniedForever) {
        return null;
      }
      return await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.medium,
          timeLimit: Duration(seconds: 8),
        ),
      );
    } catch (_) {
      return null;
    }
  }
}

import 'dart:async';
import 'dart:convert';

import 'package:geolocator/geolocator.dart';
import 'package:http/http.dart' as http;

import '../data/pakistani_cities.dart';
import 'user_profile_service.dart';
import 'weather_service.dart';

/// API key constant for the keyed provider (WeatherAPI.com).
///
/// `'YOUR_API_KEY'` means "no key configured" — everything then
/// runs on the free Open-Meteo Forecast + Geocoding APIs, which
/// need no key at all. A key pasted in Settings is stored in Hive
/// only (never in the repo, never in code) and always wins over
/// this constant.
const String weatherApiKey = 'YOUR_API_KEY';

/// Which provider actually served a [WeatherDetail]. Shown in the
/// UI as an honest "Live · Open-Meteo" / "Live · WeatherAPI.com"
/// badge — the user always knows where the numbers came from.
enum WeatherDataSource { weatherApi, openMeteo }

/// One hour of the "Next 24 Hours" strip.
class HourlyWeather {
  const HourlyWeather({
    required this.time,
    required this.temperatureC,
    required this.condition,
    required this.precipProbability,
    required this.isDay,
  });

  /// Local time at the city.
  final DateTime time;
  final double temperatureC;
  final WeatherCondition condition;

  /// Chance of precipitation, 0–100.
  final int precipProbability;
  final bool isDay;
}

/// One day of the "By Day" forecast.
class DailyWeather {
  const DailyWeather({
    required this.date,
    required this.condition,
    required this.tempMinC,
    required this.tempMaxC,
    required this.precipProbability,
    required this.sunrise,
    required this.sunset,
    required this.uvMax,
  });

  /// Local date at the city.
  final DateTime date;
  final WeatherCondition condition;
  final double tempMinC;
  final double tempMaxC;

  /// Max chance of precipitation for the day, 0–100.
  final int precipProbability;
  final DateTime? sunrise;
  final DateTime? sunset;
  final double? uvMax;
}

/// Everything the Weather tab shows for one city.
///
/// Built from WeatherAPI.com when a key is configured, otherwise
/// from Open-Meteo (free, no key) — the shape is identical either
/// way, so the UI never cares which provider answered.
class WeatherDetail {
  const WeatherDetail({
    required this.cityName,
    required this.country,
    required this.latitude,
    required this.longitude,
    required this.localTime,
    required this.temperatureC,
    required this.feelsLikeC,
    required this.condition,
    required this.conditionLabel,
    required this.isDay,
    required this.tempMaxC,
    required this.tempMinC,
    required this.humidity,
    required this.dewPointC,
    required this.windKmh,
    required this.windDegree,
    required this.windGustKmh,
    required this.pressureHpa,
    required this.visibilityKm,
    required this.uvIndex,
    required this.cloudCoverPct,
    required this.precipMm,
    required this.precipProbability,
    required this.sunrise,
    required this.sunset,
    required this.hourly,
    required this.daily,
    required this.source,
    required this.usAqi,
    required this.severeStormAlert,
  });

  final String cityName;
  final String country;
  final double latitude;
  final double longitude;

  /// Current local time at the city (from the provider, so the
  /// hero clock is the city's clock, not the phone's).
  final DateTime localTime;

  final double temperatureC;
  final double feelsLikeC;
  final WeatherCondition condition;

  /// Human condition label ("Partly cloudy", "Light rain", …).
  final String conditionLabel;

  /// True when the provider says it is daytime at the city.
  final bool isDay;

  /// Today's high / low.
  final double tempMaxC;
  final double tempMinC;

  /// Relative humidity, 0–100.
  final int humidity;

  /// Dew point in °C, or null when the provider has none.
  final double? dewPointC;

  final double windKmh;

  /// Wind direction in degrees (0 = North, 90 = East).
  final int windDegree;

  /// Wind gusts in km/h, or null when the provider has none.
  final double? windGustKmh;

  /// Surface pressure in hPa.
  final double pressureHpa;

  /// Visibility in km, or null when the provider has none.
  final double? visibilityKm;

  /// Current UV index, or null when the provider has none.
  final double? uvIndex;

  /// Cloud cover, 0–100.
  final int cloudCoverPct;

  /// Precipitation expected today, in mm.
  final double precipMm;

  /// Chance of precipitation right now, 0–100.
  final int precipProbability;

  final DateTime? sunrise;
  final DateTime? sunset;

  /// Next 24 hours, oldest first.
  final List<HourlyWeather> hourly;

  /// Daily forecast (7–10 days), oldest first.
  final List<DailyWeather> daily;

  final WeatherDataSource source;

  /// US AQI (best effort, Open-Meteo air-quality API), or null
  /// when it could not be fetched — the tile then shows pressure
  /// instead of air quality.
  final int? usAqi;

  /// True when the keyed provider reports a severe weather alert
  /// for the city (WeatherAPI.com alerts). Always false on the
  /// Open-Meteo path, which has no alerts endpoint.
  final bool severeStormAlert;

  /// Short AQI label for the metrics tile, or null without data.
  String? get aqiLabel =>
      usAqi == null ? null : WeatherApiService.aqiLabel(usAqi!);

  /// Compass direction (N, NE, E, …) for the wind tile.
  String get windCompass {
    const List<String> dirs = <String>[
      'N',
      'NNE',
      'NE',
      'ENE',
      'E',
      'ESE',
      'SE',
      'SSE',
      'S',
      'SSW',
      'SW',
      'WSW',
      'W',
      'WNW',
      'NW',
      'NNW',
    ];
    return dirs[((windDegree % 360) / 22.5).round() % 16];
  }
}

/// Detailed live weather for the Weather tab (v4.14).
///
/// Structured for WeatherAPI.com (`api.weatherapi.com`) with a
/// key, and with a SMART AUTOMATIC FALLBACK to the free
/// Open-Meteo Forecast + Geocoding APIs whenever the key is
/// missing (`'YOUR_API_KEY'`), the key is rejected, the provider
/// rate-limits (429), or any keyed call fails. The fallback covers
/// every field the UI needs, so the tab works 100% live
/// immediately with no key and never crashes on a provider
/// failure — it only ever throws [WeatherException] when BOTH
/// providers are unreachable, and the UI turns that into a retry
/// card instead of fake data.
class WeatherApiService {
  WeatherApiService({
    http.Client? client,
    UserProfileService? profileService,
    LocationResolver? locationResolver,
  })  : _client = client ?? http.Client(),
        _locationResolver = locationResolver ?? _defaultLocationResolver {
    // Assigned here (not via an initializing formal) because the
    // public parameter name `profileService` differs from the
    // private field `_profileService`.
    _profileService = profileService;
  }

  final http.Client _client;
  UserProfileService? _profileService;
  final LocationResolver _locationResolver;

  /// Effective key: the Hive-pasted key wins; otherwise the
  /// compiled-in constant. Empty or `'YOUR_API_KEY'` means no key.
  String get _effectiveKey {
    final String saved = _profileService?.weatherApiKey.trim() ?? '';
    if (saved.isNotEmpty) return saved;
    return weatherApiKey;
  }

  bool get _hasKey {
    final String key = _effectiveKey;
    return key.isNotEmpty && key != 'YOUR_API_KEY';
  }

  /// True when a key is configured (Settings or the constant).
  /// The UI shows the honest data source either way.
  bool get hasConfiguredKey => _hasKey;

  /// Full detail for a city. Keyed provider first when a key is
  /// configured, Open-Meteo fallback on any keyed failure.
  /// Throws [WeatherException] only when both providers fail.
  Future<WeatherDetail> fetchWeather(CityResult city) async {
    if (_hasKey) {
      try {
        return await _fetchWeatherApi(
          city.latitude,
          city.longitude,
          city.name,
          city.country,
        );
      } catch (_) {
        // Any keyed failure falls through to Open-Meteo.
      }
    }
    return _fetchOpenMeteo(
      city.latitude,
      city.longitude,
      city.name,
      city.country,
    );
  }

  /// Full detail for the device position. The city name comes from
  /// the keyed provider when a key is configured (WeatherAPI
  /// reverse-resolves `lat,lon` to a real place name); on the
  /// Open-Meteo path it is the nearest known Pakistani city, or
  /// "Your location" when no listed city is nearby — a name is
  /// never invented. Throws [WeatherException] when the position
  /// is unavailable or both providers fail.
  Future<WeatherDetail> fetchWeatherForCurrentPosition() async {
    Position? position;
    try {
      position = await _locationResolver();
    } catch (_) {
      position = null;
    }
    if (position == null) {
      throw const WeatherException('Location is unavailable.');
    }
    if (_hasKey) {
      try {
        return await _fetchWeatherApi(
          position.latitude,
          position.longitude,
          '',
          '',
        );
      } catch (_) {
        // Fall through to Open-Meteo below.
      }
    }
    final KnownCity? near = nearestKnownCity(
      position.latitude,
      position.longitude,
    );
    return _fetchOpenMeteo(
      position.latitude,
      position.longitude,
      near?.name ?? 'Your location',
      near == null ? '' : 'Pakistan',
    );
  }

  /// City search with live autocomplete. Keyed provider search
  /// when a key is configured, otherwise the Open-Meteo
  /// Geocoding API (global — no country filter, unlike the home
  /// screen's Pakistan-only search). Returns at most 8 matches;
  /// an empty query returns []. Throws [WeatherException] when
  /// the search cannot be performed.
  Future<List<CityResult>> searchCities(String query) async {
    final String trimmed = query.trim();
    if (trimmed.isEmpty) return <CityResult>[];

    if (_hasKey) {
      try {
        final Uri uri = Uri.https(
          'api.weatherapi.com',
          '/v1/search.json',
          <String, String>{'key': _effectiveKey, 'q': trimmed},
        );
        final http.Response response =
            await _client.get(uri).timeout(const Duration(seconds: 10));
        if (response.statusCode == 200) {
          final List<dynamic> list =
              jsonDecode(response.body) as List<dynamic>;
          return list.map((dynamic e) {
            final Map<String, dynamic> j = e as Map<String, dynamic>;
            return CityResult(
              name: (j['name'] as String?) ?? '',
              admin1: (j['region'] as String?) ?? '',
              country: (j['country'] as String?) ?? '',
              latitude: (j['lat'] as num).toDouble(),
              longitude: (j['lon'] as num).toDouble(),
            );
          }).toList();
        }
        // Any non-200 (bad key, rate limit) falls through below.
      } catch (_) {
        // Fall through to Open-Meteo.
      }
    }

    final Uri uri = Uri.https(
      'geocoding-api.open-meteo.com',
      '/v1/search',
      <String, String>{
        'name': trimmed,
        'count': '8',
        'language': 'en',
        'format': 'json',
      },
    );
    late final http.Response response;
    try {
      response = await _client.get(uri).timeout(const Duration(seconds: 10));
    } on TimeoutException {
      throw const WeatherException('City search timed out.');
    } catch (e) {
      throw WeatherException('Could not reach the city search ($e).');
    }
    if (response.statusCode != 200) {
      throw WeatherException('City search returned ${response.statusCode}.');
    }
    try {
      final Map<String, dynamic> body =
          jsonDecode(response.body) as Map<String, dynamic>;
      final List<dynamic>? results = body['results'] as List<dynamic>?;
      if (results == null) return <CityResult>[];
      return results
          .map((dynamic e) =>
              CityResult.fromJson(e as Map<String, dynamic>))
          .toList();
    } catch (e) {
      throw WeatherException('City search results were unreadable ($e).');
    }
  }

  // ------------------------------------------------------------------
  // WeatherAPI.com (keyed provider)
  // ------------------------------------------------------------------

  Future<WeatherDetail> _fetchWeatherApi(
    double latitude,
    double longitude,
    String cityName,
    String country,
  ) async {
    final Uri uri = Uri.https(
      'api.weatherapi.com',
      '/v1/forecast.json',
      <String, String>{
        'key': _effectiveKey,
        'q':
            '${latitude.toStringAsFixed(4)},${longitude.toStringAsFixed(4)}',
        'days': '10',
        'aqi': 'yes',
        'alerts': 'yes',
      },
    );
    late final http.Response response;
    try {
      response = await _client.get(uri).timeout(const Duration(seconds: 12));
    } on TimeoutException {
      throw const WeatherException('WeatherAPI timed out.');
    } catch (e) {
      throw WeatherException('Could not reach WeatherAPI ($e).');
    }
    if (response.statusCode == 401 ||
        response.statusCode == 403 ||
        response.statusCode == 429) {
      throw WeatherException(
          'WeatherAPI returned ${response.statusCode}.');
    }
    if (response.statusCode != 200) {
      throw WeatherException(
          'WeatherAPI returned ${response.statusCode}.');
    }

    final Map<String, dynamic> body;
    try {
      body = jsonDecode(response.body) as Map<String, dynamic>;
      final Map<String, dynamic> location =
          body['location'] as Map<String, dynamic>;
      final Map<String, dynamic> current =
          body['current'] as Map<String, dynamic>;
      final Map<String, dynamic> forecast =
          body['forecast'] as Map<String, dynamic>;
      final List<dynamic> forecastDays =
          forecast['forecastday'] as List<dynamic>;
      if (forecastDays.isEmpty) {
        throw const WeatherException('WeatherAPI returned no forecast.');
      }

      final DateTime localTime =
          DateTime.parse(location['localtime'] as String);
      final Map<String, dynamic> day0 =
          (forecastDays.first as Map<String, dynamic>)['day']
              as Map<String, dynamic>;
      final Map<String, dynamic> astro0 =
          (forecastDays.first as Map<String, dynamic>)['astro']
              as Map<String, dynamic>;

      // Next 24 hours: every hour entry at or after now, oldest
      // first. The API returns local times, so the comparison is
      // in the city's own frame.
      final List<HourlyWeather> hourly = <HourlyWeather>[];
      for (final dynamic fd in forecastDays) {
        final List<dynamic> hours =
            (fd as Map<String, dynamic>)['hour'] as List<dynamic>;
        for (final dynamic h in hours) {
          final Map<String, dynamic> hj = h as Map<String, dynamic>;
          final DateTime t = DateTime.parse(hj['time'] as String);
          if (t.isBefore(localTime)) continue;
          hourly.add(HourlyWeather(
            time: t,
            temperatureC: (hj['temp_c'] as num).toDouble(),
            condition: _conditionFromWeatherApiCode(
                (hj['condition']['code'] as num).toInt()),
            precipProbability:
                (hj['chance_of_rain'] as num?)?.toInt() ?? 0,
            isDay: (hj['is_day'] as num?)?.toInt() == 1,
          ));
          if (hourly.length >= 24) break;
        }
        if (hourly.length >= 24) break;
      }

      final List<DailyWeather> daily = forecastDays.map((dynamic fd) {
        final Map<String, dynamic> fj = fd as Map<String, dynamic>;
        final Map<String, dynamic> day = fj['day'] as Map<String, dynamic>;
        final Map<String, dynamic> astro = fj['astro'] as Map<String, dynamic>;
        final DateTime date = DateTime.parse(fj['date'] as String);
        return DailyWeather(
          date: date,
          condition: _conditionFromWeatherApiCode(
              (day['condition']['code'] as num).toInt()),
          tempMinC: (day['mintemp_c'] as num).toDouble(),
          tempMaxC: (day['maxtemp_c'] as num).toDouble(),
          precipProbability:
              (day['daily_chance_of_rain'] as num?)?.toInt() ?? 0,
          sunrise: _parseAstroTime(date, astro['sunrise'] as String?),
          sunset: _parseAstroTime(date, astro['sunset'] as String?),
          uvMax: (day['uv'] as num?)?.toDouble(),
        );
      }).toList();

      final Map<String, dynamic> cond =
          current['condition'] as Map<String, dynamic>;
      final int code = (cond['code'] as num).toInt();
      final Map<String, dynamic>? airQuality =
          current['air_quality'] as Map<String, dynamic>?;
      final int? usEpa = (airQuality?['us-epa-index'] as num?)?.toInt();

      return WeatherDetail(
        cityName: (location['name'] as String?)?.isNotEmpty == true
            ? location['name'] as String
            : cityName,
        country: (location['country'] as String?)?.isNotEmpty == true
            ? location['country'] as String
            : country,
        latitude: (location['lat'] as num).toDouble(),
        longitude: (location['lon'] as num).toDouble(),
        localTime: localTime,
        temperatureC: (current['temp_c'] as num).toDouble(),
        feelsLikeC: (current['feelslike_c'] as num).toDouble(),
        condition: _conditionFromWeatherApiCode(code),
        conditionLabel: (cond['text'] as String?) ?? '—',
        isDay: (current['is_day'] as num?)?.toInt() == 1,
        tempMaxC: (day0['maxtemp_c'] as num).toDouble(),
        tempMinC: (day0['mintemp_c'] as num).toDouble(),
        humidity: (current['humidity'] as num).toInt(),
        dewPointC: (current['dewpoint_c'] as num?)?.toDouble(),
        windKmh: (current['wind_kph'] as num).toDouble(),
        windDegree: (current['wind_degree'] as num).toInt(),
        windGustKmh: (current['gust_kph'] as num?)?.toDouble(),
        pressureHpa: (current['pressure_mb'] as num).toDouble(),
        visibilityKm: (current['vis_km'] as num?)?.toDouble(),
        uvIndex: (current['uv'] as num?)?.toDouble(),
        cloudCoverPct: (current['cloud'] as num).toInt(),
        precipMm: (day0['totalprecip_mm'] as num?)?.toDouble() ?? 0.0,
        precipProbability: hourly.isNotEmpty
            ? hourly.first.precipProbability
            : (day0['daily_chance_of_rain'] as num?)?.toInt() ?? 0,
        sunrise: _parseAstroTime(
            DateTime.parse(
                (forecastDays.first as Map<String, dynamic>)['date']
                    as String),
            astro0['sunrise'] as String?),
        sunset: _parseAstroTime(
            DateTime.parse(
                (forecastDays.first as Map<String, dynamic>)['date']
                    as String),
            astro0['sunset'] as String?),
        hourly: hourly,
        daily: daily,
        source: WeatherDataSource.weatherApi,
        usAqi: usEpa == null ? null : _usAqiFromEpaIndex(usEpa),
        severeStormAlert: _hasSevereAlert(body['alerts']),
      );
    } catch (e) {
      if (e is WeatherException) rethrow;
      throw WeatherException('WeatherAPI data was unreadable ($e).');
    }
  }

  /// Maps a WeatherAPI.com condition code to the app's condition.
  static WeatherCondition _conditionFromWeatherApiCode(int code) {
    switch (code) {
      case 1000:
        return WeatherCondition.clear;
      case 1003:
        return WeatherCondition.partlyCloudy;
      case 1006:
        return WeatherCondition.cloudy;
      case 1009:
        return WeatherCondition.overcast;
      case 1030:
      case 1135:
      case 1147:
        return WeatherCondition.fog;
      case 1063:
      case 1150:
      case 1153:
      case 1180:
      case 1183:
      case 1186:
      case 1189:
      case 1240:
        return WeatherCondition.rain;
      case 1192:
      case 1195:
      case 1243:
      case 1246:
        return WeatherCondition.heavyRain;
      case 1168:
      case 1171:
        return WeatherCondition.drizzle;
      case 1069:
      case 1072:
      case 1198:
      case 1201:
      case 1204:
      case 1207:
      case 1237:
      case 1249:
      case 1252:
        return WeatherCondition.rain;
      case 1087:
      case 1273:
      case 1276:
      case 1279:
      case 1282:
        return WeatherCondition.thunderstorm;
      case 1066:
      case 1114:
      case 1117:
      case 1210:
      case 1213:
      case 1216:
      case 1219:
      case 1222:
      case 1225:
      case 1255:
      case 1258:
        return WeatherCondition.snow;
      default:
        return WeatherCondition.cloudy;
    }
  }

  /// Parses a WeatherAPI astro time ("06:12 AM") on the given date.
  /// Null on any unparsable value — the tile hides the time.
  static DateTime? _parseAstroTime(DateTime date, String? value) {
    if (value == null) return null;
    final RegExpMatch? m =
        RegExp(r'^(\d{1,2}):(\d{2})\s*([AP]M)$').firstMatch(value.trim());
    if (m == null) return null;
    int hour = int.parse(m.group(1)!);
    final int minute = int.parse(m.group(2)!);
    if (m.group(3) == 'PM' && hour != 12) hour += 12;
    if (m.group(3) == 'AM' && hour == 12) hour = 0;
    return DateTime(date.year, date.month, date.day, hour, minute);
  }

  /// True when the WeatherAPI alerts block holds a severe storm
  /// alert (severe / extreme severity, or a storm-family event).
  /// Only the keyed path has alerts; Open-Meteo never sets this.
  static bool _hasSevereAlert(dynamic alertsJson) {
    if (alertsJson is! Map<String, dynamic>) return false;
    final List<dynamic>? alerts = alertsJson['alert'] as List<dynamic>?;
    if (alerts == null) return false;
    for (final dynamic a in alerts) {
      if (a is! Map<String, dynamic>) continue;
      final String severity =
          (a['severity'] as String?)?.toLowerCase() ?? '';
      final String event = (a['event'] as String?)?.toLowerCase() ?? '';
      if (severity == 'severe' || severity == 'extreme') return true;
      if (event.contains('storm') ||
          event.contains('thunder') ||
          event.contains('tornado') ||
          event.contains('hurricane') ||
          event.contains('cyclone') ||
          event.contains('flood')) {
        return true;
      }
    }
    return false;
  }

  /// WeatherAPI's 1–6 US EPA index is not the 0–500 US AQI scale
  /// — map it to a representative AQI value for the tile.
  static int _usAqiFromEpaIndex(int epaIndex) {
    switch (epaIndex) {
      case 1:
        return 25;
      case 2:
        return 75;
      case 3:
        return 125;
      case 4:
        return 175;
      case 5:
        return 250;
      default:
        return 350;
    }
  }

  // ------------------------------------------------------------------
  // Open-Meteo (free fallback, no key)
  // ------------------------------------------------------------------

  Future<WeatherDetail> _fetchOpenMeteo(
    double latitude,
    double longitude,
    String cityName,
    String country,
  ) async {
    final Uri uri = Uri.https(
      'api.open-meteo.com',
      '/v1/forecast',
      <String, String>{
        'latitude': latitude.toStringAsFixed(4),
        'longitude': longitude.toStringAsFixed(4),
        'current':
            'temperature_2m,relative_humidity_2m,apparent_temperature,is_day,precipitation,weather_code,cloud_cover,pressure_msl,wind_speed_10m,wind_direction_10m,wind_gusts_10m',
        'hourly':
            'temperature_2m,weather_code,precipitation_probability,is_day,relative_humidity_2m,dew_point_2m,visibility,uv_index',
        'daily':
            'weather_code,temperature_2m_max,temperature_2m_min,sunrise,sunset,uv_index_max,precipitation_probability_max,precipitation_sum',
        'timezone': 'auto',
        'forecast_days': '10',
      },
    );

    // Air quality is best-effort and runs in parallel — a failure
    // only drops the AQI line from one tile, never the forecast.
    final Future<int?> aqFuture =
        _fetchUsAqi(latitude, longitude).catchError((_) => null);

    late final http.Response response;
    try {
      response = await _client.get(uri).timeout(const Duration(seconds: 12));
    } on TimeoutException {
      throw const WeatherException('Open-Meteo timed out.');
    } catch (e) {
      throw WeatherException('Could not reach Open-Meteo ($e).');
    }
    if (response.statusCode != 200) {
      throw WeatherException(
          'Open-Meteo returned ${response.statusCode}.');
    }

    try {
      final Map<String, dynamic> body =
          jsonDecode(response.body) as Map<String, dynamic>;
      final Map<String, dynamic> current =
          body['current'] as Map<String, dynamic>;
      final Map<String, dynamic> hourlyJson =
          body['hourly'] as Map<String, dynamic>;
      final Map<String, dynamic> dailyJson =
          body['daily'] as Map<String, dynamic>;

      final DateTime now = DateTime.parse(current['time'] as String);
      final List<dynamic> hourTimes = hourlyJson['time'] as List<dynamic>;
      final List<dynamic> hourTemps =
          hourlyJson['temperature_2m'] as List<dynamic>;
      final List<dynamic> hourCodes =
          hourlyJson['weather_code'] as List<dynamic>;
      final List<dynamic> hourPrecipProb =
          hourlyJson['precipitation_probability'] as List<dynamic>;
      final List<dynamic> hourIsDay = hourlyJson['is_day'] as List<dynamic>;
      final List<dynamic> hourDew =
          hourlyJson['dew_point_2m'] as List<dynamic>;
      final List<dynamic> hourVis =
          hourlyJson['visibility'] as List<dynamic>;
      final List<dynamic> hourUv = hourlyJson['uv_index'] as List<dynamic>;

      // Index of the current hour — everything "now" (dew point,
      // visibility, UV, current precip chance) is read from here.
      int nowIndex = 0;
      for (int i = 0; i < hourTimes.length; i++) {
        if (!DateTime.parse(hourTimes[i] as String).isBefore(now)) {
          nowIndex = i;
          break;
        }
        nowIndex = i;
      }

      final List<HourlyWeather> hourly = <HourlyWeather>[];
      for (int i = nowIndex;
          i < hourTimes.length && hourly.length < 24;
          i++) {
        hourly.add(HourlyWeather(
          time: DateTime.parse(hourTimes[i] as String),
          temperatureC: (hourTemps[i] as num).toDouble(),
          condition: WeatherCondition.fromWmoCode(
              (hourCodes[i] as num).toInt()),
          precipProbability: (hourPrecipProb[i] as num?)?.toInt() ?? 0,
          isDay: (hourIsDay[i] as num?)?.toInt() == 1,
        ));
      }

      final List<dynamic> dayTimes = dailyJson['time'] as List<dynamic>;
      final List<dynamic> dayCodes =
          dailyJson['weather_code'] as List<dynamic>;
      final List<dynamic> dayMax =
          dailyJson['temperature_2m_max'] as List<dynamic>;
      final List<dynamic> dayMin =
          dailyJson['temperature_2m_min'] as List<dynamic>;
      final List<dynamic> daySunrise = dailyJson['sunrise'] as List<dynamic>;
      final List<dynamic> daySunset = dailyJson['sunset'] as List<dynamic>;
      final List<dynamic> dayUvMax =
          dailyJson['uv_index_max'] as List<dynamic>;
      final List<dynamic> dayPrecipProb =
          dailyJson['precipitation_probability_max'] as List<dynamic>;
      final List<dynamic> dayPrecipSum =
          dailyJson['precipitation_sum'] as List<dynamic>;

      final List<DailyWeather> daily = <DailyWeather>[];
      for (int i = 0; i < dayTimes.length; i++) {
        daily.add(DailyWeather(
          date: DateTime.parse(dayTimes[i] as String),
          condition: WeatherCondition.fromWmoCode(
              (dayCodes[i] as num).toInt()),
          tempMinC: (dayMin[i] as num).toDouble(),
          tempMaxC: (dayMax[i] as num).toDouble(),
          precipProbability:
              (dayPrecipProb[i] as num?)?.toInt() ?? 0,
          sunrise: DateTime.tryParse(daySunrise[i] as String),
          sunset: DateTime.tryParse(daySunset[i] as String),
          uvMax: (dayUvMax[i] as num?)?.toDouble(),
        ));
      }

      final int wmoCode = (current['weather_code'] as num).toInt();
      final WeatherCondition condition =
          WeatherCondition.fromWmoCode(wmoCode);
      final int? usAqi = await aqFuture;

      return WeatherDetail(
        cityName: cityName,
        country: country,
        latitude: latitude,
        longitude: longitude,
        localTime: now,
        temperatureC: (current['temperature_2m'] as num).toDouble(),
        feelsLikeC: (current['apparent_temperature'] as num).toDouble(),
        condition: condition,
        conditionLabel: condition.label,
        isDay: (current['is_day'] as num?)?.toInt() == 1,
        tempMaxC: daily.isNotEmpty ? daily.first.tempMaxC : 0,
        tempMinC: daily.isNotEmpty ? daily.first.tempMinC : 0,
        humidity: (current['relative_humidity_2m'] as num).toInt(),
        dewPointC: (hourDew[nowIndex] as num?)?.toDouble(),
        windKmh: (current['wind_speed_10m'] as num).toDouble(),
        windDegree: (current['wind_direction_10m'] as num).toInt(),
        windGustKmh: (current['wind_gusts_10m'] as num?)?.toDouble(),
        pressureHpa: (current['pressure_msl'] as num).toDouble(),
        visibilityKm: (hourVis[nowIndex] as num?) == null
            ? null
            : (hourVis[nowIndex] as num).toDouble() / 1000,
        uvIndex: (hourUv[nowIndex] as num?)?.toDouble(),
        cloudCoverPct: (current['cloud_cover'] as num).toInt(),
        precipMm: daily.isNotEmpty
            ? (dayPrecipSum[0] as num?)?.toDouble() ?? 0.0
            : (current['precipitation'] as num?)?.toDouble() ?? 0.0,
        precipProbability: hourly.isNotEmpty
            ? hourly.first.precipProbability
            : 0,
        sunrise: daily.isNotEmpty ? daily.first.sunrise : null,
        sunset: daily.isNotEmpty ? daily.first.sunset : null,
        hourly: hourly,
        daily: daily,
        source: WeatherDataSource.openMeteo,
        usAqi: usAqi,
        // Open-Meteo has no alerts endpoint — severe-storm
        // mapping never fires on this path.
        severeStormAlert: false,
      );
    } catch (e) {
      if (e is WeatherException) rethrow;
      throw WeatherException('Open-Meteo data was unreadable ($e).');
    }
  }

  /// Best-effort US AQI from the Open-Meteo air-quality API.
  /// Null on any failure — the caller shows pressure instead.
  Future<int?> _fetchUsAqi(double latitude, double longitude) async {
    final Uri uri = Uri.https(
      'air-quality-api.open-meteo.com',
      '/v1/air-quality',
      <String, String>{
        'latitude': latitude.toStringAsFixed(4),
        'longitude': longitude.toStringAsFixed(4),
        'hourly': 'us_aqi',
        'timezone': 'auto',
        'forecast_days': '1',
      },
    );
    final http.Response response =
        await _client.get(uri).timeout(const Duration(seconds: 6));
    if (response.statusCode != 200) return null;
    final Map<String, dynamic> body =
        jsonDecode(response.body) as Map<String, dynamic>;
    final Map<String, dynamic> hourly =
        body['hourly'] as Map<String, dynamic>;
    final List<dynamic> values = hourly['us_aqi'] as List<dynamic>;
    if (values.isEmpty) return null;
    final num? first = values.first as num?;
    return first?.toInt();
  }

  /// Short US AQI label for the metrics tile.
  static String aqiLabel(int usAqi) {
    if (usAqi <= 50) return 'Good';
    if (usAqi <= 100) return 'Moderate';
    if (usAqi <= 150) return 'Unhealthy for sensitive groups';
    if (usAqi <= 200) return 'Unhealthy';
    if (usAqi <= 300) return 'Very unhealthy';
    return 'Hazardous';
  }

  /// Device position via geolocator, shared with
  /// [WeatherService]. Null on any failure — the caller falls
  /// back to Kharian instead of crashing.
  static Future<Position?> _defaultLocationResolver() =>
      WeatherService.resolveDevicePosition();
}

/// Weather data shown in the live-weather chip.
///
/// Phase 1: a stub that returns a clearly marked placeholder snapshot.
/// Phase 3 wires this to Open-Meteo (free, no API key) + geolocator,
/// with Kharian as the default/fallback city.
class WeatherSnapshot {
  const WeatherSnapshot({
    required this.temperatureC,
    required this.city,
    required this.condition,
    required this.isLive,
  });

  final double temperatureC;
  final String city;
  final String condition;

  /// True only once the snapshot comes from the live Open-Meteo API.
  /// The UI shows no "live" badge while this is false.
  final bool isLive;

  String get display => '${temperatureC.round()}° $city';
}

class WeatherService {
  const WeatherService();

  /// Placeholder snapshot — NOT live data. Phase 3 replaces this with
  /// Open-Meteo's Forecast API (default city Kharian, device location
  /// via geolocator when available).
  Future<WeatherSnapshot> currentWeather() async {
    return const WeatherSnapshot(
      temperatureC: 28,
      city: 'Lahore',
      condition: 'Sunny',
      isLive: false,
    );
  }
}

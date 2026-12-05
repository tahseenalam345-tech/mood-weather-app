import 'package:material_ui/material_ui.dart';

import 'screens/home_screen.dart';
import 'services/weather_service.dart';

void main() {
  runApp(const MoodWeatherApp());
}

/// Root of the Mood Weather App.
///
/// Phase 1: home screen + mood system. Phase 2: animated weather.
/// Phase 3: live Open-Meteo weather + quote polish. Phase 4:
/// interactions (tap ripple, tilt, share card). Later phases add mood
/// log + weekly report (Phase 5) and polish + APK (Phase 6).
class MoodWeatherApp extends StatelessWidget {
  const MoodWeatherApp({super.key, this.weatherService});

  /// Injectable for tests — production code leaves it null and the
  /// home screen creates a real [WeatherService].
  final WeatherService? weatherService;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Mood Weather',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(useMaterial3: true),
      home: HomeScreen(weatherService: weatherService),
    );
  }
}

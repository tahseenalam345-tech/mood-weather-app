import 'package:hive_flutter/hive_flutter.dart';
import 'package:material_ui/material_ui.dart';

import 'screens/home_screen.dart';
import 'services/mood_log_service.dart';
import 'services/weather_service.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Daily mood log (Phase 5): open the Hive box before the app
  // starts so the home screen always has a live log service. If
  // storage cannot be opened, the app still starts — the home
  // screen shows an honest "log unavailable" card instead.
  MoodLogService? logService;
  try {
    await Hive.initFlutter();
    logService = await MoodLogService.open();
  } catch (_) {
    logService = null;
  }

  runApp(MoodWeatherApp(moodLogService: logService));
}

/// Root of the Mood Weather App.
///
/// Phase 1: home screen + mood system. Phase 2: animated weather.
/// Phase 3: live Open-Meteo weather + quote polish. Phase 4:
/// interactions (tap ripple, tilt, share card). Phase 5: daily mood
/// log + weekly report. Later phases add polish + APK (Phase 6).
class MoodWeatherApp extends StatelessWidget {
  const MoodWeatherApp({super.key, this.weatherService, this.moodLogService});

  /// Injectable for tests — production code leaves it null and the
  /// home screen creates a real [WeatherService].
  final WeatherService? weatherService;

  /// Injectable for tests — production code passes the Hive-backed
  /// log service opened in [main].
  final MoodLogService? moodLogService;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Mood Weather',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(useMaterial3: true),
      home: HomeScreen(
        weatherService: weatherService,
        moodLogService: moodLogService,
      ),
    );
  }
}

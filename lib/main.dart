import 'package:material_ui/material_ui.dart';

import 'screens/home_screen.dart';

void main() {
  runApp(const MoodWeatherApp());
}

/// Root of the Mood Weather App.
///
/// Phase 1: home screen + mood system. Later phases add animated weather
/// (Phase 2), live Open-Meteo weather (Phase 3), interactions (Phase 4),
/// mood log + weekly report (Phase 5) and polish + APK (Phase 6).
class MoodWeatherApp extends StatelessWidget {
  const MoodWeatherApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Mood Weather',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(useMaterial3: true),
      home: const HomeScreen(),
    );
  }
}

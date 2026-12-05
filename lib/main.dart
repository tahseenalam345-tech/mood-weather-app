import 'package:hive_flutter/hive_flutter.dart';
import 'package:material_ui/material_ui.dart';

import 'screens/app_shell.dart';
import 'screens/onboarding_screen.dart';
import 'services/mood_log_service.dart';
import 'services/user_profile_service.dart';
import 'services/weather_service.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Daily mood log (Phase 5) + user profile (v2 onboarding): open
  // the Hive boxes before the app starts. If storage cannot be
  // opened, the app still starts — the home screen shows honest
  // "unavailable" cards instead, and onboarding is skipped.
  MoodLogService? logService;
  UserProfileService? profileService;
  try {
    await Hive.initFlutter();
    logService = await MoodLogService.open();
    profileService = await UserProfileService.open();
  } catch (_) {
    logService = null;
    profileService = null;
  }

  runApp(MoodWeatherApp(
    moodLogService: logService,
    profileService: profileService,
  ));
}

/// Root of the Mood Weather App.
///
/// v2: onboarding (first launch) → app shell with bottom navigation
/// (Home / Log / Report / Settings). Phase 1: home screen + mood
/// system. Phase 2: animated weather. Phase 3: live Open-Meteo
/// weather + quote polish. Phase 4: interactions (tap ripple, tilt,
/// share card). Phase 5: daily mood log + weekly report. v2:
/// mockup-faithful liquid design, multi-page shell, onboarding,
/// personalised greetings, settings, custom icon, per-mood music /
/// Tilawat.
class MoodWeatherApp extends StatelessWidget {
  const MoodWeatherApp({
    super.key,
    this.moodLogService,
    this.profileService,
    this.weatherService,
  });

  /// Injectable for tests — production passes the Hive-backed log
  /// service opened in [main].
  final MoodLogService? moodLogService;

  /// Injectable for tests — production passes the Hive-backed
  /// profile service opened in [main].
  final UserProfileService? profileService;

  /// Injectable for tests — production leaves it null and the shell
  /// creates a real [WeatherService].
  final WeatherService? weatherService;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Mood Weather',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        fontFamily: 'Roboto',
      ),
      home: _Root(
        moodLogService: moodLogService,
        profileService: profileService,
        weatherService: weatherService,
      ),
    );
  }
}

/// Picks onboarding vs the app shell, and re-shows onboarding when
/// the user resets it from Settings.
class _Root extends StatefulWidget {
  const _Root({
    required this.moodLogService,
    required this.profileService,
    required this.weatherService,
  });

  final MoodLogService? moodLogService;
  final UserProfileService? profileService;
  final WeatherService? weatherService;

  @override
  State<_Root> createState() => _RootState();
}

class _RootState extends State<_Root> {
  bool _showOnboarding = false;

  @override
  void initState() {
    super.initState();
    // First launch: onboarding, unless storage failed (then the app
    // opens directly — onboarding cannot be saved anyway).
    _showOnboarding = widget.profileService != null &&
        !(widget.profileService!.onboardingDone);
  }

  @override
  Widget build(BuildContext context) {
    if (_showOnboarding && widget.profileService != null) {
      return OnboardingScreen(
        profileService: widget.profileService!,
        weatherService: widget.weatherService ?? WeatherService(),
        onDone: () => setState(() => _showOnboarding = false),
      );
    }
    return AppShell(
      moodLogService: widget.moodLogService,
      profileService: widget.profileService,
      weatherService: widget.weatherService,
      onResetOnboarding: () async {
        // Reset the flag so the flow can run again, then show it.
        await widget.profileService?.setOnboardingDone(false);
        if (mounted) setState(() => _showOnboarding = true);
      },
    );
  }
}

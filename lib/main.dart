import 'package:hive_flutter/hive_flutter.dart';
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'screens/app_shell.dart';
import 'screens/onboarding_screen.dart';
import 'services/auth_service.dart';
import 'services/cloud_mood_log_service.dart';
import 'services/mood_log_service.dart';
import 'services/supabase_service.dart';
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

  // Supabase Auth + cloud database (v4.6). Init never throws: when
  // there is no network or the config is wrong, the app keeps
  // working in local/guest mode and sign-in simply reports itself
  // as unavailable. The anon key is public by design — Row Level
  // Security is what protects user data.
  AuthService authService;
  CloudMoodLogService? cloudLogService;
  final bool supabaseAvailable = await SupabaseService.initialize();
  if (supabaseAvailable) {
    final SupabaseClient client = SupabaseService.client;
    authService = AuthService(backend: SupabaseAuthBackend(client));
    cloudLogService =
        CloudMoodLogService(SupabaseMoodLogCloudStore(client));
  } else {
    authService = AuthService();
  }

  runApp(MoodWeatherApp(
    moodLogService: logService,
    profileService: profileService,
    authService: authService,
    cloudLogService: cloudLogService,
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
/// Tilawat. v4.6: Supabase Auth + cloud mood-log sync (guest mode
/// keeps working exactly as before when logged out).
class MoodWeatherApp extends StatelessWidget {
  const MoodWeatherApp({
    super.key,
    this.moodLogService,
    this.profileService,
    this.weatherService,
    this.authService,
    this.cloudLogService,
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

  /// Injectable for tests — production passes the [AuthService]
  /// built in [main]. Null in older tests: the app runs in guest
  /// mode and the Settings account card reports sign-in as
  /// unavailable.
  final AuthService? authService;

  /// Injectable for tests — production passes the cloud log service
  /// built in [main]. Null means mood logs stay local only.
  final CloudMoodLogService? cloudLogService;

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
        authService: authService,
        cloudLogService: cloudLogService,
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
    required this.authService,
    required this.cloudLogService,
  });

  final MoodLogService? moodLogService;
  final UserProfileService? profileService;
  final WeatherService? weatherService;
  final AuthService? authService;
  final CloudMoodLogService? cloudLogService;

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
      authService: widget.authService,
      cloudLogService: widget.cloudLogService,
      onResetOnboarding: () async {
        // Reset the flag so the flow can run again, then show it.
        await widget.profileService?.setOnboardingDone(false);
        if (mounted) setState(() => _showOnboarding = true);
      },
    );
  }
}

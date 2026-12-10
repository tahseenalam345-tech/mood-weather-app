import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:material_ui/material_ui.dart';

import 'package:mood_weather_app/main.dart';
import 'package:mood_weather_app/services/auth_service.dart';
import 'package:mood_weather_app/services/mood_log_service.dart';
import 'package:mood_weather_app/services/user_profile_service.dart';
import 'package:mood_weather_app/services/weather_service.dart';

import 'test_helpers.dart';

/// Minimal fake backend for the launch-flow tests: sign-in always
/// succeeds and never touches the network, so no test creates a
/// real user in the project. The wrong-password path is covered in
/// auth_screen_test.dart.
class _LaunchFakeBackend implements AuthBackend {
  _LaunchFakeBackend({AppUser? user}) : _currentUser = user;

  AppUser? _currentUser;
  final StreamController<AuthStateEvent> _events =
      StreamController<AuthStateEvent>.broadcast();

  @override
  Future<({AppUser? user, bool needsEmailConfirmation})> signUp({
    required String email,
    required String password,
    String? displayName,
  }) async {
    final AppUser user =
        AppUser(id: 'u-1', email: email, displayName: displayName);
    _currentUser = user;
    _events.add(AuthStateEvent.signedIn);
    return (user: user, needsEmailConfirmation: false);
  }

  @override
  Future<AppUser?> signIn({
    required String email,
    required String password,
  }) async {
    _currentUser = AppUser(id: 'u-1', email: email);
    _events.add(AuthStateEvent.signedIn);
    return _currentUser;
  }

  @override
  Future<void> resetPassword(String email) async {}

  @override
  Future<void> updatePassword(String newPassword) async {}

  @override
  Future<void> signOut() async {
    _currentUser = null;
    _events.add(AuthStateEvent.signedOut);
  }

  @override
  AppUser? get currentUser => _currentUser;

  @override
  Stream<AuthStateEvent> get authStateChanges => _events.stream;

  Future<void> dispose() => _events.close();
}

class _FakeWeatherService extends WeatherService {
  @override
  Future<WeatherSnapshot> currentWeather() async {
    return const WeatherSnapshot(
      temperatureC: 28,
      city: 'Lahore',
      condition: WeatherCondition.clear,
      humidity: 40,
      windKmh: 8,
      isLive: true,
    );
  }

  @override
  Future<WeatherSnapshot> weatherAt(
      double latitude, double longitude, String city) async {
    return WeatherSnapshot(
      temperatureC: 28,
      city: city,
      condition: WeatherCondition.clear,
      humidity: 40,
      windKmh: 8,
      isLive: true,
    );
  }

  @override
  Future<List<ForecastDay>> forecastForCurrent() async {
    return _fakeForecast();
  }

  @override
  Future<List<ForecastDay>> dailyForecast(
      double latitude, double longitude) async {
    return _fakeForecast();
  }

  @override
  Future<List<CityResult>> searchCities(String query) async {
    return const [
      CityResult(
        name: 'Lahore',
        admin1: 'Punjab',
        country: 'Pakistan',
        latitude: 31.5204,
        longitude: 74.3587,
      ),
    ];
  }

  List<ForecastDay> _fakeForecast() {
    final DateTime today = DateTime.now();
    return List<ForecastDay>.generate(7, (i) {
      return ForecastDay(
        date: today.add(Duration(days: i)),
        condition: WeatherCondition.clear,
        tempMaxC: 28,
        tempMinC: 18,
      );
    });
  }
}

void main() {
  late Directory tempDir;
  late MoodLogService logService;
  late UserProfileService profileService;

  setUpAll(() async {
    disableGoogleFontsFetching();
    mockSensorsMethodChannel();
    tempDir = await Directory.systemTemp.createTemp('launch_flow_widget');
    Hive.init(tempDir.path);
    logService = await MoodLogService.open();
    profileService = await UserProfileService.open();
  });

  tearDownAll(() async {
    await tempDir.delete(recursive: true);
  });

  testWidgets('launch gate: guest continues to single-page onboarding',
      (tester) async {
    final _LaunchFakeBackend backend = _LaunchFakeBackend();
    final AuthService service = AuthService(backend: backend);
    addTearDown(backend.dispose);
    await tester.runAsync(() async {
      await profileService.setOnboardingDone(false);
      await profileService.setName('');
    });

    await tester.pumpWidget(MoodWeatherApp(
      weatherService: _FakeWeatherService(),
      moodLogService: logService,
      profileService: profileService,
      authService: service,
    ));
    await tester.pump(const Duration(milliseconds: 600));

    // v4.7: login FIRST at launch, with a guest escape — and no X
    // button at the gate (guest is the way out).
    expect(find.text('Welcome back'), findsOneWidget);
    expect(find.text('Continue as Guest'), findsOneWidget);
    expect(find.byIcon(Icons.close), findsNothing);

    await tester.ensureVisible(find.text('Continue as Guest'));
    await tester.tap(find.text('Continue as Guest'));
    await tester.pump(const Duration(milliseconds: 300));

    // Onboarding, all on one page.
    expect(find.text('Welcome back'), findsNothing);
    expect(find.text('What should we call you?'), findsOneWidget);
    expect(find.text('How do you usually feel during the day?'),
        findsOneWidget);
    expect(find.text('Music or Tilawat?'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('signed-in user skips the launch gate', (tester) async {
    final _LaunchFakeBackend backend = _LaunchFakeBackend(
      user: const AppUser(
        id: 'u-1',
        email: 'user@example.com',
        displayName: 'Tahseen',
      ),
    );
    final AuthService service = AuthService(backend: backend);
    addTearDown(backend.dispose);
    await tester.runAsync(() async {
      await profileService.setOnboardingDone(false);
      await profileService.setName('');
    });

    await tester.pumpWidget(MoodWeatherApp(
      weatherService: _FakeWeatherService(),
      moodLogService: logService,
      profileService: profileService,
      authService: service,
    ));
    await tester.pump(const Duration(milliseconds: 600));

    // No login screen: the restored session skips the gate.
    expect(find.text('Welcome back'), findsNothing);
    expect(find.text('Continue as Guest'), findsNothing);
    expect(find.text('What should we call you?'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('returning user: gate, then guest goes straight Home',
      (tester) async {
    final _LaunchFakeBackend backend = _LaunchFakeBackend();
    final AuthService service = AuthService(backend: backend);
    addTearDown(backend.dispose);
    await tester.runAsync(() async {
      await profileService.setOnboardingDone(true);
      await profileService.setName('Tahseen');
    });

    await tester.pumpWidget(MoodWeatherApp(
      weatherService: _FakeWeatherService(),
      moodLogService: logService,
      profileService: profileService,
      authService: service,
    ));
    await tester.pump(const Duration(milliseconds: 600));

    expect(find.text('Welcome back'), findsOneWidget);

    await tester.ensureVisible(find.text('Continue as Guest'));
    await tester.tap(find.text('Continue as Guest'));
    await tester.pump(const Duration(milliseconds: 600));
    // The shell builds, then the (fake) weather snapshot lands and
    // rebuilds the home screen — each rebuild schedules new
    // flutter_animate zero-duration timers. Flush twice with a pump
    // between, so no timer is left pending at test end.
    await flushAnimateTimers(tester);
    await tester.pump(const Duration(milliseconds: 300));
    await flushAnimateTimers(tester);

    // Onboarding is done, so the guest lands straight on Home.
    expect(find.text('Mood Weather'), findsOneWidget);
    expect(find.text('HOW ARE YOU FEELING TODAY?'), findsOneWidget);
    expect(find.text('What should we call you?'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('sign-in from the gate leads to onboarding',
      (tester) async {
    final _LaunchFakeBackend backend = _LaunchFakeBackend();
    final AuthService service = AuthService(backend: backend);
    addTearDown(backend.dispose);
    await tester.runAsync(() async {
      await profileService.setOnboardingDone(false);
      await profileService.setName('');
    });

    await tester.pumpWidget(MoodWeatherApp(
      weatherService: _FakeWeatherService(),
      moodLogService: logService,
      profileService: profileService,
      authService: service,
    ));
    await tester.pump(const Duration(milliseconds: 600));

    expect(find.text('Welcome back'), findsOneWidget);
    await tester.enterText(
      find.byType(TextField).at(0),
      'user@example.com',
    );
    await tester.enterText(find.byType(TextField).at(1), 'secret123');
    await tester.tap(find.text('Sign in'));
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('Welcome back'), findsNothing);
    expect(find.text('What should we call you?'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}

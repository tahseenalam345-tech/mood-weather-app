import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:material_ui/material_ui.dart';

import 'package:mood_weather_app/main.dart';
import 'package:mood_weather_app/services/mood_log_service.dart';
import 'package:mood_weather_app/services/user_profile_service.dart';
import 'package:mood_weather_app/services/weather_service.dart';

import 'test_helpers.dart';

/// The onboarding flow lives in its own file on purpose: as the 5th
/// test in widget_test.dart it hung the suite (a test-ordering /
/// state interaction — the same lesson as the bare-MaterialApp test
/// in v1), while the identical test passes instantly alone.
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
    tempDir = await Directory.systemTemp.createTemp('onboarding_widget');
    Hive.init(tempDir.path);
    logService = await MoodLogService.open();
    profileService = await UserProfileService.open();
  });

  tearDownAll(() async {
    await tempDir.delete(recursive: true);
  });

  testWidgets('Onboarding shows every question on one page and completes',
      (tester) async {
    // Reset the profile so onboarding shows. Hive writes are real
    // file IO — they must run in the real async zone (runAsync),
    // because the test body's fake-async clock never drives them.
    await tester.runAsync(() async {
      await profileService.setOnboardingDone(false);
      await profileService.setName('');
      await profileService.setAnswers(q1: '', q2: '', q3: '');
      await profileService.setCity(name: '', latitude: null, longitude: null);
    });

    // No authService here: the launch gate is skipped and
    // onboarding shows directly, exactly as in v4.6 tests.
    await tester.pumpWidget(MoodWeatherApp(
      weatherService: _FakeWeatherService(),
      moodLogService: logService,
      profileService: profileService,
    ));
    await tester.pump(const Duration(milliseconds: 600));

    // v4.7: every question is on ONE page — all visible at once,
    // no Next/Back, no step dots.
    expect(find.textContaining('Welcome to'), findsOneWidget);
    expect(find.text('What should we call you?'), findsOneWidget);
    expect(find.text('How do you usually feel during the day?'),
        findsOneWidget);
    expect(find.text('What helps you relax?'), findsOneWidget);
    expect(find.text('When do you need this app most?'), findsOneWidget);
    expect(find.text('Which city is home?'), findsOneWidget);
    expect(find.text('Music or Tilawat?'), findsOneWidget);
    expect(find.text('Next'), findsNothing);
    expect(find.text('Back'), findsNothing);

    // Start stays disabled until a name is entered.
    final Finder startButton = find.text('Start');
    expect(startButton, findsOneWidget);
    await tester.ensureVisible(startButton);
    await tester.tap(startButton);
    await tester.pump(const Duration(milliseconds: 200));
    expect(profileService.onboardingDone, isFalse);

    // Name (first TextField on the page).
    await tester.enterText(find.byType(TextField).first, 'Tahseen');
    await tester.pump(const Duration(milliseconds: 200));

    // The three personality questions. 'Music' appears twice on the
    // page (a Q2 option and the audio card), so pick options with
    // unique labels.
    await tester.ensureVisible(find.text('Mostly upbeat'));
    await tester.tap(find.text('Mostly upbeat'));
    await tester.pump(const Duration(milliseconds: 200));
    await tester.ensureVisible(find.text('Quiet time'));
    await tester.tap(find.text('Quiet time'));
    await tester.pump(const Duration(milliseconds: 200));
    await tester.ensureVisible(find.text('Evenings'));
    await tester.tap(find.text('Evenings'));
    await tester.pump(const Duration(milliseconds: 200));

    // City: type and pick the fake result (second TextField).
    await tester.ensureVisible(find.byType(TextField).at(1));
    await tester.enterText(find.byType(TextField).at(1), 'Lahore');
    await tester.pump(const Duration(milliseconds: 300));
    await tester.ensureVisible(find.text('Lahore, Punjab'));
    await tester.tap(find.text('Lahore, Punjab'));
    await tester.pump(const Duration(milliseconds: 300));

    // Audio choice: Tilawat (unique label; 'Music' is ambiguous).
    await tester.ensureVisible(find.text('Tilawat'));
    await tester.tap(find.text('Tilawat'));
    await tester.pump(const Duration(milliseconds: 200));

    // Start. Tapping Start runs _finish, which does five
    // sequential Hive writes. Each write needs a pump (fake-async
    // microtask) plus real time for the disk flush, so drive them
    // in a loop until the app shell appears. (Hive's put updates
    // the in-memory box at once, so reading onboardingDone cannot
    // tell us the writes finished — only the shell appearing proves
    // _finish reached onDone.)
    await tester.ensureVisible(startButton);
    await tester.tap(startButton);
    for (int i = 0; i < 20; i++) {
      await tester.pump(const Duration(milliseconds: 200));
      await tester.runAsync(() async {
        await Future<void>.delayed(const Duration(milliseconds: 200));
      });
      if (find.text('Mood Weather').evaluate().isNotEmpty) break;
    }
    await tester.pump(const Duration(milliseconds: 300));
    // Flush flutter_animate's zero-duration delay timers (hero + mood
    // orbs are built with the app shell above).
    await flushAnimateTimers(tester);

    // The app shell now shows, greeting by name.
    expect(find.text('Mood Weather'), findsOneWidget);
    expect(find.textContaining('Tahseen'), findsWidgets);
    expect(profileService.onboardingDone, isTrue);
    expect(profileService.name, 'Tahseen');
    expect(profileService.q1, 'Mostly upbeat');
    expect(profileService.q2, 'Quiet time');
    expect(profileService.q3, 'Evenings');
    expect(profileService.cityName, 'Lahore');
    expect(tester.takeException(), isNull);
  });
}

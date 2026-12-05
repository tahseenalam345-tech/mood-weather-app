import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:material_ui/material_ui.dart';

import 'package:mood_weather_app/main.dart';
import 'package:mood_weather_app/screens/home_screen.dart';
import 'package:mood_weather_app/services/mood_log_service.dart';
import 'package:mood_weather_app/services/weather_service.dart';
import 'package:mood_weather_app/widgets/mood_log_card.dart';

import 'test_helpers.dart';

/// Fixed live snapshot so widget tests never touch geolocator or the
/// network.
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

  setUpAll(() async {
    disableGoogleFontsFetching();
    mockSensorsMethodChannel();
    tempDir = await Directory.systemTemp.createTemp('mood_log_widget');
    Hive.init(tempDir.path);
    logService = await MoodLogService.open();
  });

  tearDownAll(() async {
    // NOTE: Box.close()/Hive.close() hang here after a Hive write in
    // this widget-test environment (the close future never returns,
    // with or without runAsync), while the same close works fine in
    // the plain-Dart mood_log_service_test. The app itself never
    // closes the box — it stays open for the app's lifetime — so
    // teardown only removes the temp files and lets the test
    // process exit.
    await tempDir.delete(recursive: true);
  });

  setUp(() async {
    await logService.clear();
  });

  Future<void> pumpApp(WidgetTester tester) async {
    await tester.pumpWidget(MoodWeatherApp(
      weatherService: _FakeWeatherService(),
      moodLogService: logService,
    ));
    // Bounded pumps only: the weather painters run repeating
    // controllers, so pumpAndSettle would never settle.
    await tester.pump(const Duration(milliseconds: 600));
    // Flush flutter_animate's zero-duration delay timers (created
    // during the frame above, after that pump's clock elapse).
    await flushAnimateTimers(tester);
  }

  testWidgets('Home screen shows title and all six moods',
      (tester) async {
    await pumpApp(tester);

    expect(find.text('Mood Weather'), findsOneWidget);
    for (final label in [
      'Khush',
      'Udaas',
      'Ghussa',
      'Thaka Hua',
      'Pareshan',
      'Pur-Sukoon',
    ]) {
      expect(find.text(label), findsOneWidget);
    }
    expect(find.text('HOW ARE YOU FEELING TODAY?'), findsOneWidget);
    expect(find.text('Share Mood & Weather Card'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Bottom navigation switches between Home, Log, Report, Settings',
      (tester) async {
    await pumpApp(tester);

    // All four tabs are present in the bottom bar. 'Settings' also
    // appears as the (offstage) Settings page title, so it is found
    // twice in the IndexedStack tree.
    expect(find.text('Home'), findsOneWidget);
    expect(find.text('Log'), findsOneWidget);
    expect(find.text('Report'), findsOneWidget);
    expect(find.text('Settings'), findsWidgets);

    // Log tab: the full log page.
    await tester.tap(find.text('Log'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Your Mood Log'), findsOneWidget);
    expect(find.text('MOOD LOG — THIS WEEK'), findsOneWidget);

    // Report tab: the full report page.
    await tester.tap(find.text('Report'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Weekly Report'), findsOneWidget);

    // Settings tab.
    await tester.tap(find.text('Settings'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Settings'), findsWidgets);
    expect(find.text('YOUR NAME'), findsOneWidget);
    expect(find.text('BACKGROUND AUDIO'), findsOneWidget);

    // Back to Home.
    await tester.tap(find.text('Home'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('HOW ARE YOU FEELING TODAY?'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Log and report show honest empty states before any pick',
      (tester) async {
    await pumpApp(tester);

    // Home's weekly report card shows the empty state (the report
    // tab shows the same card, so it appears twice in the tree).
    expect(find.text('WEEKLY REPORT'), findsWidgets);
    expect(
        find.text('No moods logged this week yet. Pick a mood each day '
            'and your week will show up here — like 60% sunny, '
            '40% rainy.'),
        findsWidgets);

    // Log tab empty state.
    await tester.tap(find.text('Log'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('MOOD LOG — THIS WEEK'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Picking a mood logs today and updates the report',
      (tester) async {
    await pumpApp(tester);

    await tester.ensureVisible(find.text('Ghussa'));
    await tester.tap(find.text('Ghussa'));
    // The Hive write is real file IO, not fake-clock work: let real
    // time pass so the write and the log refresh land.
    await tester.runAsync(() async {
      await Future<void>.delayed(const Duration(milliseconds: 500));
    });
    await tester.pump(const Duration(milliseconds: 200));

    // The tap switched the mood — the quote is now a Ghussa quote.
    expect(
      find.text('"The storm is within. Breathe through the fire, '
          'let it fade."'),
      findsOneWidget,
    );
    // The report is built from the one logged day only (Home card).
    expect(
      find.descendant(
        of: find.byType(HomeScreen),
        matching: find.text('Every logged day was stormy — 100% Stormy.'),
      ),
      findsOneWidget,
    );
    expect(find.text('100%'), findsOneWidget);
    expect(find.text('1 of 7 days logged'), findsOneWidget);
    // Today in the log card (Log tab) now shows Ghussa's storm
    // icon. The card lives on the Log tab, so navigate there first
    // — default finders skip the offstage tabs in the IndexedStack.
    await tester.tap(find.text('Log'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(
      find.descendant(
        of: find.byType(MoodLogCard),
        matching: find.byIcon(Icons.thunderstorm),
      ),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });
}

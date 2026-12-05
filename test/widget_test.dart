import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:material_ui/material_ui.dart';

import 'package:mood_weather_app/main.dart';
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
}

void main() {
  late Directory tempDir;
  late MoodLogService logService;

  setUpAll(() async {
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

  testWidgets('Home screen shows title and all six moods',
      (tester) async {
    await tester.pumpWidget(MoodWeatherApp(
      weatherService: _FakeWeatherService(),
      moodLogService: logService,
    ));
    // Bounded pumps only: the weather painters run repeating
    // controllers, so pumpAndSettle would never settle.
    await tester.pump(const Duration(milliseconds: 600));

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

  testWidgets('Log and report show honest empty states before any pick',
      (tester) async {
    await tester.pumpWidget(MoodWeatherApp(
      weatherService: _FakeWeatherService(),
      moodLogService: logService,
    ));
    await tester.pump(const Duration(milliseconds: 600));

    expect(find.text('MOOD LOG — THIS WEEK'), findsOneWidget);
    expect(find.text('WEEKLY REPORT'), findsOneWidget);
    expect(
        find.text('No moods logged this week yet. Pick a mood each day '
            'and your week will show up here — like 60% sunny, '
            '40% rainy.'),
        findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Picking a mood logs today and updates the report',
      (tester) async {
    await tester.pumpWidget(MoodWeatherApp(
      weatherService: _FakeWeatherService(),
      moodLogService: logService,
    ));
    await tester.pump(const Duration(milliseconds: 600));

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
    // Today in the log card now shows Ghussa's storm icon.
    expect(
      find.descendant(
        of: find.byType(MoodLogCard),
        matching: find.byIcon(Icons.thunderstorm),
      ),
      findsOneWidget,
    );
    // The report is built from the one logged day only.
    expect(find.text('Every logged day was stormy — 100% Stormy.'),
        findsOneWidget);
    expect(find.text('100%'), findsOneWidget);
    expect(find.text('1 of 7 days logged'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}

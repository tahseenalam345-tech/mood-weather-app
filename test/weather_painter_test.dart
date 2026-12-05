import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mood_weather_app/data/quotes.dart';
import 'package:mood_weather_app/main.dart';
import 'package:mood_weather_app/models/mood.dart';
import 'package:mood_weather_app/services/mood_log_service.dart';
import 'package:mood_weather_app/services/weather_service.dart';
import 'package:mood_weather_app/theme/mood_theme.dart';
import 'package:mood_weather_app/widgets/weather_canvas.dart';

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
    tempDir = await Directory.systemTemp.createTemp('mood_log_painter');
    Hive.init(tempDir.path);
    logService = await MoodLogService.open();
  });

  // NOTE: the Hive box is deliberately not closed here — Box.close()
  // hangs after a write in this widget-test environment (same reason
  // as in widget_test.dart); the app never closes the box either.
  tearDownAll(() async {
    await tempDir.delete(recursive: true);
  });

  setUp(() async {
    await logService.clear();
  });

  test('MoodTheme.lerp blends themes at the midpoint', () {
    final MoodTheme a = MoodTheme.byMood[Mood.khush]!;
    final MoodTheme b = MoodTheme.byMood[Mood.udaas]!;
    final MoodTheme mid = MoodTheme.lerp(a, b, 0.5);
    expect(mid.gradientTop, Color.lerp(a.gradientTop, b.gradientTop, 0.5));
    expect(mid.orbGlow, Color.lerp(a.orbGlow, b.orbGlow, 0.5));
    expect(mid.gradientTop, isNot(a.gradientTop));
    expect(mid.gradientTop, isNot(b.gradientTop));
  });

  test('WeatherPainter paints every mood without throwing', () {
    for (final Mood mood in Mood.values) {
      final WeatherPainter painter = WeatherPainter(
        fromMood: mood,
        toMood: mood,
        morph: 1.0,
        time: 0.25,
        theme: MoodTheme.byMood[mood]!,
      );
      final ui.PictureRecorder recorder = ui.PictureRecorder();
      painter.paint(Canvas(recorder), const Size(390, 844));
      final ui.Picture picture = recorder.endRecording();
      picture.dispose();
    }
  });

  test('WeatherPainter paints ripples and tilt without throwing', () {
    for (final Mood mood in Mood.values) {
      // At several loop times, including just after the wrap where
      // the late-born ripple is still alive.
      for (final double time in <double>[0.25, 0.26, 0.001]) {
        final WeatherPainter painter = WeatherPainter(
          fromMood: mood,
          toMood: mood,
          morph: 1.0,
          time: time,
          theme: MoodTheme.byMood[mood]!,
          ripples: <Ripple>[
            Ripple(
              position: const Offset(0.5, 0.5),
              birth: 14.0,
              mood: mood,
              seed: 0,
            ),
            // Ripple born just before the 60 s loop wraps.
            Ripple(
              position: const Offset(0.2, 0.8),
              birth: 59.9,
              mood: mood,
              seed: 1,
            ),
          ],
          tilt: const Offset(0.5, -0.3),
        );
        final ui.PictureRecorder recorder = ui.PictureRecorder();
        painter.paint(Canvas(recorder), const Size(390, 844));
        recorder.endRecording().dispose();
      }
    }
  });

  test('WeatherPainter paints mid-morph and at loop edges', () {
    // Cross-fade halfway between two moods, at several loop times.
    for (final double time in <double>[0.0, 0.33, 0.66, 0.99]) {
      final WeatherPainter painter = WeatherPainter(
        fromMood: Mood.khush,
        toMood: Mood.ghussa,
        morph: 0.5,
        time: time,
        theme: MoodTheme.lerp(
          MoodTheme.byMood[Mood.khush]!,
          MoodTheme.byMood[Mood.ghussa]!,
          0.5,
        ),
      );
      final ui.PictureRecorder recorder = ui.PictureRecorder();
      painter.paint(Canvas(recorder), const Size(390, 844));
      recorder.endRecording().dispose();
    }
  });

  testWidgets('Home screen morphs through every mood without errors',
      (tester) async {
    await tester.pumpWidget(MoodWeatherApp(
      weatherService: _FakeWeatherService(),
      moodLogService: logService,
    ));
    await tester.pump(const Duration(milliseconds: 500));
    for (final Mood mood in Mood.values) {
      // The second orb row sits below the fold in the 800x600 test
      // viewport — scroll it into view or the tap misses.
      await tester.ensureVisible(find.text(mood.labelRoman));
      await tester.pump(const Duration(milliseconds: 300));
      await tester.tap(find.text(mood.labelRoman));
      await tester.pump(const Duration(milliseconds: 200));
      // Let the 900 ms morph finish.
      await tester.pump(const Duration(milliseconds: 1000));
      expect(tester.takeException(), isNull);
      // The tap registered: the quote is now this mood's first quote.
      expect(find.text('"${moodQuotes[mood]![0]}"'), findsOneWidget);
    }
    expect(find.text('Mood Weather'), findsOneWidget);
  });
}

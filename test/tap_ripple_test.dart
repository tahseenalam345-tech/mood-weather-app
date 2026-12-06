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
import 'package:mood_weather_app/widgets/live_atmosphere_background.dart';
import 'package:mood_weather_app/widgets/rain_canvas.dart';
import 'package:mood_weather_app/widgets/tap_ripple_layer.dart';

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
    tempDir = await Directory.systemTemp.createTemp('mood_log_ripple');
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

  test('RipplePainter paints ripples for every mood without throwing', () {
    for (final Mood mood in Mood.values) {
      // At several loop times, including just after the wrap where
      // the late-born ripple is still alive.
      for (final double time in <double>[0.25, 0.26, 0.001]) {
        final RipplePainter painter = RipplePainter(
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
        );
        final ui.PictureRecorder recorder = ui.PictureRecorder();
        painter.paint(Canvas(recorder), const Size(390, 844));
        recorder.endRecording().dispose();
      }
    }
  });

  test('Ripple progress wraps across the 60 s loop boundary', () {
    // Born at 59.9 s, read at 0.1 s of the next loop: 0.2 s old.
    expect(Ripple.progress(59.9, 0.1), closeTo(0.2 / 1.4, 0.001));
    // Born at 14 s, read at 15 s: 1 s old, nearly done.
    expect(Ripple.progress(14.0, 15.0), closeTo(1.0 / 1.4, 0.001));
    // Born at 14 s, read at 16 s: expired.
    expect(Ripple.progress(14.0, 16.0), greaterThanOrEqualTo(1.0));
  });

  test('RainPainter paints the rain field without throwing', () {
    for (final double time in <double>[0.0, 0.25, 0.5, 0.99]) {
      final RainPainter painter = RainPainter(time: time);
      final ui.PictureRecorder recorder = ui.PictureRecorder();
      painter.paint(Canvas(recorder), const Size(390, 844));
      recorder.endRecording().dispose();
    }
    // The painter only repaints when the clock moves.
    expect(RainPainter(time: 0.1).shouldRepaint(RainPainter(time: 0.2)),
        isTrue);
    expect(RainPainter(time: 0.1).shouldRepaint(RainPainter(time: 0.1)),
        isFalse);
  });

  group('LiveAtmosphereBackground (v4.2 — illustrated mesh + 3D overlays)', () {
    testWidgets(
        'renders the illustrated atmosphere (fresh pull)',
        (tester) async {
      // In the test bundle the overlay PNGs load from the
      // bundled assets and the mesh gradient is always present —
      // exactly like a fresh pull. The background must show the
      // pastel mesh + 3D overlays — never a crash, never a black
      // screen — and the content on top must render.
      await tester.pumpWidget(
        MaterialApp(
          home: LiveAtmosphereBackground(
            mood: Mood.khush,
            theme: MoodTheme.byMood[Mood.khush]!,
            child: const Scaffold(
              backgroundColor: Colors.transparent,
              body: Center(child: Text('content')),
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pump(const Duration(milliseconds: 500));
      expect(tester.takeException(), isNull);
      expect(find.text('content'), findsOneWidget);

      // Switch to a dark scene and back — the mesh morphs,
      // the Udaas flash timer starts and is cancelled on the way
      // back, still no crash. (Ending on Khush leaves no timer
      // pending at test end.)
      await tester.pumpWidget(
        MaterialApp(
          home: LiveAtmosphereBackground(
            mood: Mood.udaas,
            theme: MoodTheme.byMood[Mood.udaas]!,
            child: const Scaffold(
              backgroundColor: Colors.transparent,
              body: Center(child: Text('content')),
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pump(const Duration(milliseconds: 1000));
      expect(tester.takeException(), isNull);
      expect(find.text('content'), findsOneWidget);

      await tester.pumpWidget(
        MaterialApp(
          home: LiveAtmosphereBackground(
            mood: Mood.khush,
            theme: MoodTheme.byMood[Mood.khush]!,
            child: const Scaffold(
              backgroundColor: Colors.transparent,
              body: Center(child: Text('content')),
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pump(const Duration(milliseconds: 500));
      expect(tester.takeException(), isNull);
      expect(find.text('content'), findsOneWidget);
    });

    testWidgets('renders every mood without errors', (tester) async {
      for (final Mood mood in Mood.values) {
        await tester.pumpWidget(
          MaterialApp(
            home: LiveAtmosphereBackground(
              mood: mood,
              theme: MoodTheme.byMood[mood]!,
              child: const Scaffold(
                backgroundColor: Colors.transparent,
                body: Center(child: Text('content')),
              ),
            ),
          ),
        );
        await tester.pump(const Duration(milliseconds: 300));
        await tester.pump(const Duration(milliseconds: 300));
        expect(tester.takeException(), isNull);
        expect(find.text('content'), findsOneWidget);
      }
      // End on a light mood so the Udaas flash timer is not left
      // pending at test end.
      await tester.pumpWidget(
        MaterialApp(
          home: LiveAtmosphereBackground(
            mood: Mood.khush,
            theme: MoodTheme.byMood[Mood.khush]!,
            child: const Scaffold(
              backgroundColor: Colors.transparent,
              body: Center(child: Text('content')),
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 300));
      expect(tester.takeException(), isNull);
    });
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

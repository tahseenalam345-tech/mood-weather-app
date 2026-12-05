import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mood_weather_app/data/quotes.dart';
import 'package:mood_weather_app/main.dart';
import 'package:mood_weather_app/models/mood.dart';
import 'package:mood_weather_app/services/mood_log_service.dart';
import 'package:mood_weather_app/services/weather_service.dart';
import 'package:mood_weather_app/theme/mood_theme.dart';
import 'package:mood_weather_app/widgets/share_card.dart';
import 'package:plugin_platform_interface/plugin_platform_interface.dart';
import 'package:share_plus_platform_interface/share_plus_platform_interface.dart';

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

/// Records what the share sheet was asked to share, instead of
/// opening a real platform share sheet.
class _FakeSharePlatform extends SharePlatform
    with MockPlatformInterfaceMixin {
  List<XFile> sharedFiles = <XFile>[];
  List<String>? sharedFileNameOverrides;
  String? sharedText;

  @override
  Future<ShareResult> shareXFiles(
    List<XFile> files, {
    String? subject,
    String? text,
    Rect? sharePositionOrigin,
    List<String>? fileNameOverrides,
  }) async {
    sharedFiles = files;
    sharedFileNameOverrides = fileNameOverrides;
    sharedText = text;
    return ShareResult.unavailable;
  }
}

void main() {
  late Directory tempDir;
  late MoodLogService logService;

  setUpAll(() async {
    mockSensorsMethodChannel();
    tempDir = await Directory.systemTemp.createTemp('mood_log_share');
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

  testWidgets('ShareCard shows the live weather line only for live data',
      (tester) async {
    const WeatherSnapshot live = WeatherSnapshot(
      temperatureC: 28,
      city: 'Lahore',
      condition: WeatherCondition.clear,
      humidity: 40,
      windKmh: 8,
      isLive: true,
    );
    const WeatherSnapshot stale = WeatherSnapshot(
      temperatureC: 28,
      city: 'Lahore',
      condition: WeatherCondition.clear,
      humidity: 0,
      windKmh: 0,
      isLive: false,
    );

    await tester.pumpWidget(
      MaterialApp(
        home: ShareCard(
          mood: Mood.khush,
          theme: MoodTheme.byMood[Mood.khush]!,
          quote: moodQuotes[Mood.khush]![0],
          snapshot: live,
        ),
      ),
    );
    expect(find.text('Khush'), findsOneWidget);
    expect(find.text('"${moodQuotes[Mood.khush]![0]}"'), findsOneWidget);
    // Live weather line present for real live data.
    expect(find.text('28° Lahore · Clear'), findsOneWidget);

    await tester.pumpWidget(
      MaterialApp(
        home: ShareCard(
          mood: Mood.khush,
          theme: MoodTheme.byMood[Mood.khush]!,
          quote: moodQuotes[Mood.khush]![0],
          snapshot: stale,
        ),
      ),
    );
    await tester.pump();
    // No weather line for placeholder data — never fake live data.
    expect(find.text('28° Lahore · Clear'), findsNothing);

    await tester.pumpWidget(
      MaterialApp(
        home: ShareCard(
          mood: Mood.udaas,
          theme: MoodTheme.byMood[Mood.udaas]!,
          quote: moodQuotes[Mood.udaas]![0],
        ),
      ),
    );
    await tester.pump();
    expect(find.text('Udaas'), findsOneWidget);
    expect(find.text('28° Lahore · Clear'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Share button renders the card and hands a PNG to the share sheet',
      (tester) async {
    final _FakeSharePlatform fakeShare = _FakeSharePlatform();
    final SharePlatform original = SharePlatform.instance;
    SharePlatform.instance = fakeShare;
    addTearDown(() {
      SharePlatform.instance = original;
    });

    await tester.pumpWidget(MoodWeatherApp(
      weatherService: _FakeWeatherService(),
      moodLogService: logService,
    ));
    await tester.pump(const Duration(milliseconds: 600));

    // The share button sits below the fold in the 800x600 test
    // viewport — scroll it into view or the tap misses.
    await tester.ensureVisible(find.text('Share Mood & Weather Card'));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.text('Share Mood & Weather Card'));
    // The capture's render delay is scheduled on the fake clock, so
    // pump past it first; then let real time pass for toImage(), which
    // only completes on real time, not on fake-async pumps.
    await tester.pump(const Duration(seconds: 2));
    await tester.runAsync(() async {
      await Future<void>.delayed(const Duration(seconds: 3));
    });
    await tester.pump();

    expect(fakeShare.sharedFiles, hasLength(1));
    expect(fakeShare.sharedFiles.first.mimeType, 'image/png');
    expect(
      await fakeShare.sharedFiles.first.readAsBytes(),
      isNotEmpty,
    );
    // XFile.fromData ignores `name` off-web, so the file name must
    // travel via fileNameOverrides.
    expect(
      fakeShare.sharedFileNameOverrides,
      <String>['mood-weather-khush.png'],
    );
    expect(fakeShare.sharedText, contains('Khush'));
    expect(tester.takeException(), isNull);
  });
}

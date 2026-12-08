import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mood_weather_app/models/mood.dart';
import 'package:mood_weather_app/theme/mood_theme.dart';
import 'package:mood_weather_app/widgets/ambient_layer.dart';
import 'package:mood_weather_app/widgets/cosmos_night.dart';

import 'test_helpers.dart';

/// v4.4 — the Thaka Hua night is a real-time GPU cosmos
/// ([CosmosNight]) plus a small realistic crescent moon (16% of
/// the screen width) and a distant ringed planet (~25% opacity).
/// The shader is registered in pubspec.yaml, so it IS compiled
/// into the widget-test bundle: these tests prove the real shader
/// path builds and the moon/planet are sized right. The graceful
/// fallback (an empty box when the program cannot load, so the
/// obsidian mesh gradient underneath shows instead of a black
/// screen) is the widget's null-program branch, exercised on the
/// first frame before the async load completes.
void main() {
  setUpAll(() {
    disableGoogleFontsFetching();
  });

  Future<void> pumpThaka(WidgetTester tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: AmbientLayer(
            mood: Mood.thakaHua,
            theme: MoodTheme.byMood[Mood.thakaHua]!,
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
  }

  testWidgets('Thaka Hua shows the cosmos shader, moon and planet',
      (WidgetTester tester) async {
    await pumpThaka(tester);

    // The GPU cosmos paints full-screen behind the orb.
    expect(find.byType(CosmosNight), findsOneWidget);
    expect(
      find.byKey(const ValueKey<String>('thaka_cosmos')),
      findsOneWidget,
    );
    // The small realistic crescent moon, top-left.
    expect(
      find.byKey(const ValueKey<String>('thaka_moon')),
      findsOneWidget,
    );
    // The distant ringed planet near the upper-right horizon.
    expect(
      find.byKey(const ValueKey<String>('thaka_planet')),
      findsOneWidget,
    );

    // The moon is 16% of the screen width (the default test
    // surface is 800 px wide, so 128 px) — never the old
    // oversized 62% crescent.
    final Positioned moon = tester.widget<Positioned>(
      find.byKey(const ValueKey<String>('thaka_moon')),
    );
    expect(moon.width, 800.0 * 0.16);
    // The planet is 22% of the screen width, at ~25% opacity.
    final Positioned planet = tester.widget<Positioned>(
      find.byKey(const ValueKey<String>('thaka_planet')),
    );
    expect(planet.width, 800.0 * 0.22);
    final Opacity planetOpacity = tester.widget<Opacity>(
      find.descendant(
        of: find.byKey(const ValueKey<String>('thaka_planet')),
        matching: find.byType(Opacity),
      ),
    );
    expect(planetOpacity.opacity, 0.25);

    // The layer must still build without an exception.
    expect(tester.takeException(), isNull);
  });

  testWidgets('other moods have no cosmos, moon or planet',
      (WidgetTester tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: AmbientLayer(
            mood: Mood.khush,
            theme: MoodTheme.byMood[Mood.khush]!,
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(find.byType(CosmosNight), findsNothing);
    expect(
      find.byKey(const ValueKey<String>('thaka_cosmos')),
      findsNothing,
    );
    expect(
      find.byKey(const ValueKey<String>('thaka_moon')),
      findsNothing,
    );
    expect(
      find.byKey(const ValueKey<String>('thaka_planet')),
      findsNothing,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('CosmosNight alone renders without error',
      (WidgetTester tester) async {
    // The shader program compiles in the test bundle (it is
    // registered in pubspec.yaml), so the widget paints the
    // cosmos via CustomPaint once the async load completes; on
    // the first frame — before the load — it renders an empty
    // box instead. Either way it must never throw.
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 200,
            height: 200,
            child: CosmosNight(time: 0.5),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.byType(CosmosNight), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}

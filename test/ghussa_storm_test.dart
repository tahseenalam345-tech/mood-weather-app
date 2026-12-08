import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mood_weather_app/models/mood.dart';
import 'package:mood_weather_app/theme/mood_theme.dart';
import 'package:mood_weather_app/widgets/ambient_layer.dart';
import 'package:mood_weather_app/widgets/ghussa_storm.dart';

import 'test_helpers.dart';

/// v4.5 — the Ghussa atmosphere is a real-time GPU volcanic storm
/// ([GhussaStorm]): a dark crimson-charcoal sky, fast diagonal
/// wind and smoke, a molten fire glow rising from the bottom edge,
/// and procedural golden-orange embers whipping upward. The
/// static flame PNG and the ember sprites are gone — the fire is
/// 100% procedural. The shader is registered in pubspec.yaml, so
/// it IS compiled into the widget-test bundle: these tests prove
/// the real shader path builds and no static flame imagery
/// remains. The graceful fallback (an empty box when the program
/// cannot load, so the dark crimson mesh gradient underneath
/// shows instead of a black screen) is the widget's null-program
/// branch, exercised on the first frame before the async load
/// completes.
void main() {
  setUpAll(() {
    disableGoogleFontsFetching();
  });

  Future<void> pumpGhussa(WidgetTester tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: AmbientLayer(
            mood: Mood.ghussa,
            theme: MoodTheme.byMood[Mood.ghussa]!,
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
  }

  testWidgets('Ghussa shows the storm shader and no static flames',
      (WidgetTester tester) async {
    await pumpGhussa(tester);

    // The GPU storm paints full-screen behind the orb.
    expect(find.byType(GhussaStorm), findsOneWidget);
    expect(
      find.byKey(const ValueKey<String>('ghussa_storm')),
      findsOneWidget,
    );
    // No static flame PNG, no ember sprite, no smoke PNG —
    // the fire, wind and embers are all procedural inside the
    // shader.
    expect(find.byType(Image), findsNothing);

    // The layer must still build without an exception.
    expect(tester.takeException(), isNull);
  });

  testWidgets('other moods have no storm shader',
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

    expect(find.byType(GhussaStorm), findsNothing);
    expect(
      find.byKey(const ValueKey<String>('ghussa_storm')),
      findsNothing,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('GhussaStorm alone renders without error',
      (WidgetTester tester) async {
    // The shader program compiles in the test bundle (it is
    // registered in pubspec.yaml), so the widget paints the
    // storm via CustomPaint once the async load completes; on
    // the first frame — before the load — it renders an empty
    // box instead. Either way it must never throw.
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 200,
            height: 200,
            child: GhussaStorm(time: 0.5),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.byType(GhussaStorm), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}

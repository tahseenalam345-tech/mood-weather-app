import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mood_weather_app/models/mood.dart';
import 'package:mood_weather_app/theme/mood_theme.dart';
import 'package:mood_weather_app/widgets/liquid_orb_hero.dart';
import 'package:mood_weather_app/widgets/mood_orb.dart';
import 'package:mood_weather_app/widgets/venom_transition_overlay.dart';

import 'test_helpers.dart';

void main() {
  setUpAll(() {
    disableGoogleFontsFetching();
    mockSensorsMethodChannel();
  });

  group('Custom GLSL shaders (v5)', () {
    test('fluidSpeedFor gives higher turbulence to Ghussa/Pareshan than calm moods',
        () {
      expect(
        LiquidOrbHero.fluidSpeedFor(Mood.ghussa),
        greaterThan(LiquidOrbHero.fluidSpeedFor(Mood.pareshan)),
      );
      expect(
        LiquidOrbHero.fluidSpeedFor(Mood.pareshan),
        greaterThan(LiquidOrbHero.fluidSpeedFor(Mood.khush)),
      );
      expect(
        LiquidOrbHero.fluidSpeedFor(Mood.khush),
        greaterThan(LiquidOrbHero.fluidSpeedFor(Mood.udaas)),
      );
      expect(
        LiquidOrbHero.fluidSpeedFor(Mood.udaas),
        greaterThan(LiquidOrbHero.fluidSpeedFor(Mood.thakaHua)),
      );
      expect(
        LiquidOrbHero.fluidSpeedFor(Mood.thakaHua),
        greaterThan(LiquidOrbHero.fluidSpeedFor(Mood.purSukoon)),
      );
    });

    testWidgets('both FragmentPrograms compile from asset without errors',
        (tester) async {
      final ui.FragmentProgram? orbProgram = await tester.runAsync(
        () => ui.FragmentProgram.fromAsset('shaders/liquid_orb.frag'),
      );
      final ui.FragmentProgram? venomProgram = await tester.runAsync(
        () => ui.FragmentProgram.fromAsset('shaders/venom_transition.frag'),
      );
      expect(orbProgram, isNotNull);
      expect(venomProgram, isNotNull);
    });

    testWidgets('LiquidOrbHero runs fluid shader loop and disposes cleanly',
        (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Center(
              child: LiquidOrbHero(
                mood: Mood.ghussa,
                theme: MoodTheme.byMood[Mood.ghussa]!,
              ),
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 250));
      await tester.pump(const Duration(milliseconds: 250));
      expect(tester.takeException(), isNull);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Center(
              child: LiquidOrbHero(
                mood: Mood.purSukoon,
                theme: MoodTheme.byMood[Mood.purSukoon]!,
              ),
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 700));
      await flushAnimateTimers(tester);
      expect(tester.takeException(), isNull);
    });

    testWidgets(
        'VenomTransitionOverlay renders shader path and cross-fade fallback cleanly',
        (tester) async {
      final ui.FragmentProgram? venomProgram = await tester.runAsync(
        () => ui.FragmentProgram.fromAsset('shaders/venom_transition.frag'),
      );
      final AnimationController controller = AnimationController(
        vsync: tester,
        duration: const Duration(milliseconds: 900),
      );
      final CurvedAnimation curved = CurvedAnimation(
        parent: controller,
        curve: Curves.easeInOutCubic,
      );

      // 1. Shader path with real captured oldScreen image (uHasOldScreen = 1.0).
      final ui.PictureRecorder rec = ui.PictureRecorder();
      final Canvas c = Canvas(rec);
      c.drawRect(
        const Rect.fromLTWH(0, 0, 16, 16),
        Paint()..color = const Color(0xFFFDE4D2),
      );
      final ui.Picture pic = rec.endRecording();
      final ui.Image fakeOldScreen = pic.toImageSync(16, 16);
      pic.dispose();

      await tester.pumpWidget(
        MaterialApp(
          home: SizedBox(
            width: 390,
            height: 844,
            child: VenomTransitionOverlay(
              progress: curved,
              origin: const Offset(0.25, 0.65),
              moodColor: MoodTheme.byMood[Mood.ghussa]!.orbBase,
              oldScreen: fakeOldScreen,
              program: venomProgram,
            ),
          ),
        ),
      );
      controller.forward(from: 0.0);
      await tester.pump(const Duration(milliseconds: 450));
      expect(tester.takeException(), isNull);
      await tester.pump(const Duration(milliseconds: 470));
      expect(tester.takeException(), isNull);
      fakeOldScreen.dispose();

      // 2. Fallback path when FragmentProgram is null.
      await tester.pumpWidget(
        MaterialApp(
          home: SizedBox(
            width: 390,
            height: 844,
            child: VenomTransitionOverlay(
              progress: curved,
              origin: const Offset(0.75, 0.7),
              moodColor: MoodTheme.byMood[Mood.udaas]!.orbBase,
              oldScreen: null,
              program: null,
            ),
          ),
        ),
      );
      controller.forward(from: 0.0);
      await tester.pump(const Duration(milliseconds: 425));
      expect(tester.takeException(), isNull);

      curved.dispose();
      controller.dispose();
    });

    testWidgets('MoodOrb reports global tap origin via onTapWithOrigin',
        (tester) async {
      Offset? reportedOrigin;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Center(
              child: MoodOrb(
                mood: Mood.khush,
                screenTheme: MoodTheme.byMood[Mood.khush]!,
                selected: false,
                onTap: () {},
                onTapWithOrigin: (origin) => reportedOrigin = origin,
              ),
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 100));
      await tester.tap(find.text('Khush'));
      await tester.pump(const Duration(milliseconds: 100));
      await flushAnimateTimers(tester);

      expect(reportedOrigin, isNotNull);
      expect(tester.takeException(), isNull);
    });
  });
}

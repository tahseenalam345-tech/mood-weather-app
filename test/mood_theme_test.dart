import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mood_weather_app/models/mood.dart';
import 'package:mood_weather_app/theme/mood_theme.dart';
import 'package:mood_weather_app/widgets/ambient_layer.dart';
import 'package:mood_weather_app/widgets/ghussa_storm.dart';
import 'package:mood_weather_app/widgets/khush_sunrise.dart';
import 'package:mood_weather_app/widgets/liquid_orb_hero.dart';

import 'test_helpers.dart';

void main() {
  setUpAll(() async {
    mockSensorsMethodChannel();
  });

  group('MoodTheme mesh colours (v4.1 spec)', () {
    test('each mood maps to its exact spec mesh gradient', () {
      expect(
        MoodTheme.byMood[Mood.khush]!.meshColors,
        const <Color>[
          // v4.11 — Golden Misty Meadow Sunrise: slate-blue
          // dawn sky -> golden horizon -> olive meadow.
          Color(0xFF2C4466),
          Color(0xFF4E6E8E),
          Color(0xFFE89B5A),
          Color(0xFF3D3626),
        ],
      );
      expect(
        MoodTheme.byMood[Mood.udaas]!.meshColors,
        const <Color>[
          // v4.10 — deep rainy twilight, not the old pale blue.
          Color(0xFF141B29),
          Color(0xFF243147),
          Color(0xFF384863),
          Color(0xFF4E5D78),
        ],
      );
      expect(
        MoodTheme.byMood[Mood.ghussa]!.meshColors,
        const <Color>[
          Color(0xFF140709),
          Color(0xFF2B0C10),
          Color(0xFF591618),
          Color(0xFF1E0A0C),
        ],
      );
      expect(
        MoodTheme.byMood[Mood.thakaHua]!.meshColors,
        const <Color>[
          Color(0xFF04040A),
          Color(0xFF120E24),
          Color(0xFF1E173B),
          Color(0xFF0B0818),
        ],
      );
      expect(
        MoodTheme.byMood[Mood.pareshan]!.meshColors,
        const <Color>[
          Color(0xFFE5D9F2),
          Color(0xFFC5B3E6),
          Color(0xFFA28EC7),
          Color(0xFFD5C6EC),
        ],
      );
      expect(
        MoodTheme.byMood[Mood.purSukoon]!.meshColors,
        const <Color>[
          Color(0xFFF8E1E7),
          Color(0xFFE8C1CE),
          Color(0xFFD4A3B5),
          Color(0xFFEFD2DC),
        ],
      );
    });

    test('every mood has a distinct ambient overlay and a readable accent',
        () {
      final Set<String> overlays = <String>{};
      for (final Mood mood in Mood.values) {
        final MoodTheme theme = MoodTheme.byMood[mood]!;
        // Khush has no overlay PNG (v4.3 — the sun is a pure
        // gradient glow + rotating rays) and Ghussa has none
        // either (v4.5 — the fire is procedural inside the storm
        // shader); the rest do.
        if (mood == Mood.khush || mood == Mood.ghussa) {
          expect(theme.ambientOverlay, isNull);
          continue;
        }
        expect(theme.ambientOverlay, startsWith('assets/overlays/'));
        expect(theme.ambientOverlay, endsWith('.png'));
        expect(overlays.add(theme.ambientOverlay!), isTrue,
            reason: 'each mood needs its own ambient overlay');
        // The accent must stay readable on the glass, so it is
        // never a near-white.
        expect(theme.accent.computeLuminance(), lessThan(0.55));
      }
      // The exact overlay filenames (one per mood that has one;
      // Khush is a pure-gradient sun, no PNG; Ghussa is a GPU
      // storm, no PNG).
      expect(MoodTheme.byMood[Mood.khush]!.ambientOverlay, isNull);
      expect(MoodTheme.byMood[Mood.udaas]!.ambientOverlay,
          'assets/overlays/storm_clouds.png');
      expect(MoodTheme.byMood[Mood.ghussa]!.ambientOverlay, isNull);
      expect(MoodTheme.byMood[Mood.thakaHua]!.ambientOverlay,
          'assets/overlays/moon_crescent_3d.png');
      expect(MoodTheme.byMood[Mood.pareshan]!.ambientOverlay,
          'assets/overlays/fog_bank.png');
      expect(MoodTheme.byMood[Mood.purSukoon]!.ambientOverlay,
          'assets/overlays/sakura_branch.png');
      // The animated sprites: petals (Pur-Sukoon) only. Khush
      // has none (sun glow + bokeh are pure gradients), Udaas
      // has none (v4.3 — the rain is a CustomPainter field),
      // Ghussa has none (v4.5 — the embers are procedural
      // inside the storm shader), Pareshan has none (the fog
      // itself drifts), and Thaka Hua has none (v4.4 — the
      // stars are procedural inside the cosmos shader).
      expect(MoodTheme.byMood[Mood.udaas]!.ambientSprite, isNull);
      expect(MoodTheme.byMood[Mood.ghussa]!.ambientSprite, isNull);
      // v4.4 — no cartoon star sprite: the stars are
      // procedural inside the cosmos shader.
      expect(MoodTheme.byMood[Mood.thakaHua]!.ambientSprite, isNull);
      expect(MoodTheme.byMood[Mood.purSukoon]!.ambientSprite,
          'assets/overlays/sprite_petal.png');
      expect(MoodTheme.byMood[Mood.khush]!.ambientSprite, isNull);
      expect(MoodTheme.byMood[Mood.pareshan]!.ambientSprite, isNull);
    });

    test('lerp interpolates the mesh colours', () {
      final MoodTheme a = MoodTheme.byMood[Mood.khush]!;
      final MoodTheme b = MoodTheme.byMood[Mood.udaas]!;
      final MoodTheme mid = MoodTheme.lerp(a, b, 0.5);
      for (int i = 0; i < a.meshColors.length; i++) {
        expect(
          mid.meshColors[i],
          Color.lerp(a.meshColors[i], b.meshColors[i], 0.5),
        );
        expect(mid.meshColors[i], isNot(a.meshColors[i]));
        expect(mid.meshColors[i], isNot(b.meshColors[i]));
      }
      expect(mid.accent, Color.lerp(a.accent, b.accent, 0.5));
    });
  });

  group('Adaptive contrast (v4.1 — the three dark scenes are dark)', () {
    test('light scenes keep dark charcoal text on light glass', () {
      for (final Mood mood in <Mood>[
        // v4.11 — Khush is a dark scene now (Golden Misty Meadow
        // Sunrise: the lower half is a dark olive meadow), so it
        // left this group.
        Mood.pareshan,
        Mood.purSukoon,
      ]) {
        final MoodTheme theme = MoodTheme.byMood[mood]!;
        expect(theme.isDarkScene, isFalse);
        expect(theme.textPrimary, MoodTheme.ink);
        expect(theme.textSecondary, MoodTheme.inkSoft);
        expect(theme.textFaint, MoodTheme.inkFaint);
        // Light frosted glass: white fill.
        expect(theme.cardFill, const Color(0x47FFFFFF));
      }
    });

    test('the dark scenes switch to white text on dark-tinted glass',
        () {
      for (final Mood mood in <Mood>[
        Mood.thakaHua,
        // v4.5 — Ghussa is the second dark scene: a volcanic
        // storm, so its text is crisp white too.
        Mood.ghussa,
      ]) {
        final MoodTheme theme = MoodTheme.byMood[mood]!;
        expect(theme.isDarkScene, isTrue);
        expect(theme.textPrimary, MoodTheme.paper);
        expect(theme.textFaint, MoodTheme.paperFaint);
        // Dark-tinted frosted glass: black fill.
        expect(theme.cardFill, const Color(0x40000000));
        // The accent is a brighter cut of the palette on the
        // dark scenes, so the nav, rings and bars stay visible
        // on the deep background.
        expect(theme.accent.computeLuminance(), greaterThan(0.3));
      }
      // Thaka Hua keeps the paperSoft secondary; Ghussa uses
      // the spec's pale rose-white (#F5E6E8) so the labels read
      // warm against the crimson storm.
      expect(MoodTheme.byMood[Mood.thakaHua]!.textSecondary,
          MoodTheme.paperSoft);
      expect(MoodTheme.byMood[Mood.ghussa]!.textSecondary,
          const Color(0xFFF5E6E8));
      // v4.10 — Udaas is the third dark scene: crisp soft-white
      // (#F0F4F8) text on frosted dark-slate glass.
      final MoodTheme udaas = MoodTheme.byMood[Mood.udaas]!;
      expect(udaas.isDarkScene, isTrue);
      expect(udaas.textPrimary, const Color(0xFFF0F4F8));
      expect(udaas.textSecondary, const Color(0xC2F0F4F8));
      expect(udaas.textFaint, const Color(0x8CF0F4F8));
      expect(udaas.cardFill, const Color(0x40000000));
      expect(udaas.accent.computeLuminance(), greaterThan(0.3));
      // v4.11 — Khush is the fourth dark scene: Golden Misty
      // Meadow Sunrise, crisp warm-ivory (#FFF9F0) text on
      // dark-tinted frosted glass (black 0.28).
      final MoodTheme khush = MoodTheme.byMood[Mood.khush]!;
      expect(khush.isDarkScene, isTrue);
      expect(khush.textPrimary, const Color(0xFFFFF9F0));
      expect(khush.textSecondary, const Color(0xE6FFF9F0));
      expect(khush.textFaint, const Color(0xB3FFF9F0));
      expect(khush.cardFill, const Color(0x47000000));
      expect(khush.navFill, const Color(0x47000000));
      expect(khush.navBorder, const Color(0x40FFFFFF));
      expect(khush.accent.computeLuminance(), greaterThan(0.3));
    });

    test('lerp blends the text colours and flips the scene flag', () {
      // v4.11 — Khush is dark now, so the light side of this
      // lerp is Pareshan (the flag still flips at the midpoint).
      final MoodTheme a = MoodTheme.byMood[Mood.pareshan]!;
      final MoodTheme b = MoodTheme.byMood[Mood.thakaHua]!;
      final MoodTheme mid = MoodTheme.lerp(a, b, 0.5);
      expect(mid.textPrimary, Color.lerp(a.textPrimary, b.textPrimary, 0.5));
      expect(mid.textFaint, Color.lerp(a.textFaint, b.textFaint, 0.5));
      expect(mid.cardFill, Color.lerp(a.cardFill, b.cardFill, 0.5));
      // The scene flag flips at the midpoint, like the overlay.
      expect(MoodTheme.lerp(a, b, 0.25).isDarkScene, isFalse);
      expect(MoodTheme.lerp(a, b, 0.75).isDarkScene, isTrue);
      // The sprite flips with the same rule — and since
      // v4.4 neither Pareshan nor Thaka Hua has one, both sides
      // of the lerp are null. Ghussa's sprite is null too since
      // v4.5 (the embers are procedural inside the storm
      // shader), so a lerp from Ghussa is null on both sides.
      expect(MoodTheme.lerp(a, b, 0.25).ambientSprite, isNull);
      expect(MoodTheme.lerp(a, b, 0.75).ambientSprite, isNull);
      final MoodTheme g = MoodTheme.byMood[Mood.ghussa]!;
      expect(MoodTheme.lerp(g, a, 0.25).ambientSprite, isNull);
    });
  });

  group('Ambient overlay assets (v4.3 — 3D PNGs, no flat vectors)', () {
    test('each mood maps to its realistic 3D overlay file', () {
      // Khush has no overlay PNG — the sun is a pure radial
      // glow + rotating sunbeam rays (v4.3). Ghussa has none
      // either — the fire is a GPU storm shader (v4.5).
      expect(MoodTheme.byMood[Mood.khush]!.ambientOverlay, isNull);
      expect(MoodTheme.byMood[Mood.udaas]!.ambientOverlay,
          'assets/overlays/storm_clouds.png');
      expect(MoodTheme.byMood[Mood.ghussa]!.ambientOverlay, isNull);
      expect(MoodTheme.byMood[Mood.thakaHua]!.ambientOverlay,
          'assets/overlays/moon_crescent_3d.png');
      expect(MoodTheme.byMood[Mood.pareshan]!.ambientOverlay,
          'assets/overlays/fog_bank.png');
      expect(MoodTheme.byMood[Mood.purSukoon]!.ambientOverlay,
          'assets/overlays/sakura_branch.png');
    });

    test('header text is crisp white over the dark scenes', () {
      // The storm clouds cover the top of the screen on Udaas,
      // so the header ("Mood Weather", greeting, app-bar icons)
      // is soft-white there (#F0F4F8, v4.10) while the rest of
      // the screen keeps soft-white on the deep rainy twilight.
      // Thaka Hua and Ghussa are dark scenes, so their headers
      // are white too; every other mood keeps the dark charcoal
      // header.
      expect(MoodTheme.byMood[Mood.udaas]!.headerTextColor,
          const Color(0xFFF0F4F8));
      expect(MoodTheme.byMood[Mood.thakaHua]!.headerTextColor,
          MoodTheme.paper);
      expect(MoodTheme.byMood[Mood.ghussa]!.headerTextColor,
          MoodTheme.paper);
      for (final Mood mood in <Mood>[
        Mood.khush,
        Mood.pareshan,
        Mood.purSukoon,
      ]) {
        expect(MoodTheme.byMood[mood]!.headerTextColor, MoodTheme.ink);
      }
    });

    test('the bottom nav is solid frosted glass on every mood', () {
      // White 0.60 on light scenes, black 0.60 on the dark
      // scenes — with the BackdropFilter blur, the Ghussa fire
      // glow reads as a warm haze behind the bar, never a wash
      // over the icons. Thaka Hua is the exception: black 0.35,
      // so the deep space background shines through cleanly.
      // Udaas (v4.10) uses the same black 0.35 as Thaka Hua.
      for (final Mood mood in <Mood>[
        Mood.khush,
        Mood.pareshan,
        Mood.purSukoon,
      ]) {
        expect(MoodTheme.byMood[mood]!.navFill,
            const Color(0x99FFFFFF));
      }
      expect(MoodTheme.byMood[Mood.ghussa]!.navFill,
          const Color(0x99000000));
      expect(MoodTheme.byMood[Mood.udaas]!.navFill,
          const Color(0x59000000));
      expect(MoodTheme.byMood[Mood.thakaHua]!.navFill,
          const Color(0x59000000));
    });

    test('lerp blends the header colour and the nav fill', () {
      final MoodTheme a = MoodTheme.byMood[Mood.khush]!;
      final MoodTheme b = MoodTheme.byMood[Mood.udaas]!;
      final MoodTheme mid = MoodTheme.lerp(a, b, 0.5);
      expect(mid.headerTextColor,
          Color.lerp(a.headerTextColor, b.headerTextColor, 0.5));
      expect(mid.navFill, Color.lerp(a.navFill, b.navFill, 0.5));
    });
  });

  group('Per-mood hero assets', () {
    test('each mood has its own hero variation path', () {
      expect(Mood.khush.heroAsset, 'assets/images/hero_khush.png');
      expect(Mood.udaas.heroAsset, 'assets/images/hero_udaas.png');
      expect(Mood.ghussa.heroAsset, 'assets/images/hero_ghussa.png');
      expect(Mood.thakaHua.heroAsset, 'assets/images/hero_thaka.png');
      expect(Mood.pareshan.heroAsset, 'assets/images/hero_pareshan.png');
      expect(Mood.purSukoon.heroAsset, 'assets/images/hero_sukoon.png');
    });

    testWidgets(
        'hero falls back gracefully when no PNG exists (fresh pull)',
        (tester) async {
      // In the test bundle the hero PNGs do not exist, exactly like
      // a fresh pull before the delivered files are placed. The
      // hero must fall back to the original orb, then to a
      // gradient orb — never a broken image or an exception.
      for (final Mood mood in Mood.values) {
        await tester.pumpWidget(
          MaterialApp(
            home: LiquidOrbHero(
              mood: mood,
              theme: MoodTheme.byMood[mood]!,
            ),
          ),
        );
        await tester.pump(const Duration(milliseconds: 100));
        await tester.pump(const Duration(milliseconds: 100));
        expect(tester.takeException(), isNull);
      }
    });

    testWidgets('hero cross-fades between moods without error',
        (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: LiquidOrbHero(
            mood: Mood.khush,
            theme: MoodTheme.byMood[Mood.khush]!,
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pumpWidget(
        MaterialApp(
          home: LiquidOrbHero(
            mood: Mood.udaas,
            theme: MoodTheme.byMood[Mood.udaas]!,
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pump(const Duration(milliseconds: 300));
      expect(tester.takeException(), isNull);
    });
  });

  group('Ambient layer', () {
    testWidgets('renders the mood atmosphere (or its glow) without error',
        (tester) async {
      for (final Mood mood in Mood.values) {
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: AmbientLayer(
                mood: mood,
                theme: MoodTheme.byMood[mood]!,
              ),
            ),
          ),
        );
        // The overlay PNGs load asynchronously; pump past the
        // load. The drift controller repeats forever, so use
        // bounded pumps, never pumpAndSettle.
        await tester.pump(const Duration(milliseconds: 200));
        await tester.pump(const Duration(milliseconds: 200));
        expect(tester.takeException(), isNull);
        if (mood == Mood.khush) {
          // v4.11 — Khush has no overlay PNG at all: the Golden
          // Misty Meadow Sunrise is a real-time GPU shader
          // (slate-blue dawn sky, golden-rimmed clouds, rising
          // sun, god rays, golden valley mist, olive meadow,
          // swaying trees, birds) — no Image widgets, just the
          // KhushSunrise widget (which renders nothing if the
          // shader cannot load, so the mesh gradient shows).
          expect(find.byType(Image), findsNothing);
          expect(find.byType(KhushSunrise), findsOneWidget);
          expect(
              find.byKey(const ValueKey<String>('khush_sunrise')),
              findsOneWidget);
        } else if (mood == Mood.ghussa) {
          // v4.5 — Ghussa has no overlay PNG at all either:
          // the storm is a real-time GPU shader (dark sky, wind,
          // fire glow, procedural embers) — no Image widgets.
          expect(find.byType(Image), findsNothing);
          expect(find.byType(GhussaStorm), findsOneWidget);
          expect(
              find.byKey(const ValueKey<String>('ghussa_storm')),
              findsOneWidget);
        } else {
          // The mood's 3D overlay PNG (and its sprite, where the
          // mood has one) is actually in the tree — the sky is
          // never just the bare gradient.
          expect(find.byType(Image), findsWidgets);
        }
        if (mood == Mood.udaas) {
          // v4.3 — the rain is a real CustomPainter field, not a
          // sprite: it must be in the tree.
          expect(find.byType(CustomPaint), findsWidgets);
        }
      }
    });

    testWidgets('cross-fades between moods without error', (tester) async {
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
      await tester.pump(const Duration(milliseconds: 200));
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
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pump(const Duration(milliseconds: 300));
      expect(tester.takeException(), isNull);
    });
  });

  group('Hero orb motion (v4.3 — verified alive, not static)', () {
    testWidgets(
        'the orb breathes, floats and tilts continuously within spec',
        (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: LiquidOrbHero(
            mood: Mood.khush,
            theme: MoodTheme.byMood[Mood.khush]!,
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 100));

      // Column-major Matrix4 storage: [0] is the x scale,
      // [1] is sin(rotation), [13] is the y translation.
      List<List<double>> snapshot() => tester
          .widgetList<Transform>(find.byType(Transform))
          .map((w) => w.transform.storage.toList())
          .toList();

      final List<List<double>> atStart = snapshot();
      await tester.pump(const Duration(seconds: 1));
      final List<List<double>> atOneSecond = snapshot();
      await tester.pump(const Duration(seconds: 3));
      final List<List<double>> atFourSeconds = snapshot();
      expect(atStart.length, atOneSecond.length);
      expect(atOneSecond.length, atFourSeconds.length);

      // At least one transform actually moves — the animation
      // runs, the orb is not a static picture.
      bool moved = false;
      for (int i = 0; i < atStart.length; i++) {
        if (atStart[i] != atOneSecond[i]) moved = true;
      }
      expect(moved, isTrue,
          reason: 'the orb animation must actually run');

      // Every transform that moves stays within the spec: the
      // rotation tilt is ±0.03 rad (the old code passed ±0.03
      // TURNS to flutter_animate, which tilted the orb ±10.8°),
      // the vertical float is ±6 px, the breathing scale is
      // 0.97–1.03. Transforms that never move (e.g. the static
      // -0.5 rad highlight on the fallback orb) are excluded.
      for (int i = 0; i < atStart.length; i++) {
        if (atStart[i] == atOneSecond[i] &&
            atOneSecond[i] == atFourSeconds[i]) {
          continue;
        }
        final List<double> m = atFourSeconds[i];
        expect(m[1].abs(), lessThan(0.05),
            reason: 'rotation tilt within ±0.03 rad');
        expect(m[13].abs(), lessThanOrEqualTo(6.5),
            reason: 'vertical float within ±6 px');
        expect(m[0], inInclusiveRange(0.96, 1.04),
            reason: 'breathing scale within 0.97–1.03');
      }
      await flushAnimateTimers(tester);
      expect(tester.takeException(), isNull);
    });
  });

  group('Deep Universe — Thaka Hua (v4.4)', () {
    test('Thaka Hua is the obsidian cosmos, not the old flat purple', () {
      final MoodTheme theme = MoodTheme.byMood[Mood.thakaHua]!;
      expect(theme.gradientTop, const Color(0xFF04040A));
      expect(theme.gradientMiddle, const Color(0xFF120E24));
      expect(theme.gradientBottom, const Color(0xFF1E173B));
      // The mesh gradient is the shader's static twin, so the
      // fallback (shader unavailable) is the same night.
      expect(theme.meshColors.first, const Color(0xFF04040A));
    });

    test('the moon is a small realistic crescent + a distant planet', () {
      final MoodTheme theme = MoodTheme.byMood[Mood.thakaHua]!;
      expect(theme.ambientOverlay,
          'assets/overlays/moon_crescent_3d.png');
      expect(theme.ambientPlanet, 'assets/overlays/planet_rings.png');
      // No cartoon star sprite — the stars are procedural inside
      // the cosmos shader.
      expect(theme.ambientSprite, isNull);
      for (final Mood mood in Mood.values) {
        if (mood == Mood.thakaHua) continue;
        expect(MoodTheme.byMood[mood]!.ambientPlanet, isNull);
      }
    });

    test('the pill + nav use dark-obsidian glass on the dark scenes', () {
      final MoodTheme thaka = MoodTheme.byMood[Mood.thakaHua]!;
      expect(thaka.chipFill, const Color(0x59000000));
      expect(thaka.chipBorder, const Color(0x38FFFFFF));
      expect(thaka.navFill, const Color(0x59000000));
      expect(thaka.navBorder, const Color(0x38FFFFFF));
      // v4.5 — Ghussa uses the same dark-obsidian pill glass
      // (black 0.35 + 1px white 0.22) and nav border, but its
      // nav fill stays SOLID black 0.60 so the rising fire glow
      // reads as a warm haze behind the bar, never a wash over
      // the icons.
      final MoodTheme ghussa = MoodTheme.byMood[Mood.ghussa]!;
      expect(ghussa.chipFill, const Color(0x59000000));
      expect(ghussa.chipBorder, const Color(0x38FFFFFF));
      expect(ghussa.navFill, const Color(0x99000000));
      expect(ghussa.navBorder, const Color(0x38FFFFFF));
      for (final Mood mood in <Mood>[
        Mood.khush,
        Mood.udaas,
        Mood.pareshan,
        Mood.purSukoon,
      ]) {
        final MoodTheme theme = MoodTheme.byMood[mood]!;
        expect(theme.chipFill, const Color(0x47FFFFFF));
        expect(theme.chipBorder, const Color(0xBFFFFFFF));
        expect(theme.navBorder, const Color(0xBFFFFFFF));
      }
    });

    test('lerp blends the new glass fields', () {
      final MoodTheme a = MoodTheme.byMood[Mood.khush]!;
      final MoodTheme b = MoodTheme.byMood[Mood.thakaHua]!;
      final MoodTheme mid = MoodTheme.lerp(a, b, 0.5);
      expect(mid.chipFill, Color.lerp(a.chipFill, b.chipFill, 0.5));
      expect(mid.chipBorder, Color.lerp(a.chipBorder, b.chipBorder, 0.5));
      expect(mid.navBorder, Color.lerp(a.navBorder, b.navBorder, 0.5));
      expect(mid.ambientPlanet, b.ambientPlanet);
      expect(MoodTheme.lerp(a, b, 0.25).ambientPlanet, isNull);
    });
  });

  group('Dramatic Dark Storm — Ghussa (v4.5)', () {
    test('Ghussa is the dark crimson storm, not the old pastel pink', () {
      final MoodTheme theme = MoodTheme.byMood[Mood.ghussa]!;
      expect(theme.gradientTop, const Color(0xFF140709));
      expect(theme.gradientMiddle, const Color(0xFF2B0C10));
      expect(theme.gradientBottom, const Color(0xFF591618));
      // The mesh gradient is the shader's static twin, so the
      // fallback (shader unavailable) is the same dark storm.
      expect(theme.meshColors.first, const Color(0xFF140709));
      expect(theme.isDarkScene, isTrue);
    });

    test('Ghussa has no static flame PNG and no ember sprite', () {
      final MoodTheme theme = MoodTheme.byMood[Mood.ghussa]!;
      // The fire glow and the embers are procedural inside the
      // storm shader — nothing static to wash out.
      expect(theme.ambientOverlay, isNull);
      expect(theme.ambientSprite, isNull);
    });

    test('Ghussa text is crisp white on dark glass', () {
      final MoodTheme theme = MoodTheme.byMood[Mood.ghussa]!;
      expect(theme.textPrimary, const Color(0xFFFFFFFF));
      expect(theme.textSecondary, const Color(0xFFF5E6E8));
      expect(theme.headerTextColor, MoodTheme.paper);
      expect(theme.cardFill, const Color(0x40000000));
      expect(theme.cardBorder, const Color(0xE6FFFFFF));
    });
  });
}

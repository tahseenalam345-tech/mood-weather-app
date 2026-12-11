import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mood_weather_app/models/mood.dart';
import 'package:mood_weather_app/theme/mood_theme.dart';
import 'package:mood_weather_app/widgets/ambient_layer.dart';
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
          // v4.12.1 — textured sunrise: dawn sky, golden meadow.
          Color(0xFF6B4E71),
          Color(0xFFF2A679),
          Color(0xFFD99B66),
          Color(0xFFB87D56),
        ],
      );
      expect(
        MoodTheme.byMood[Mood.udaas]!.meshColors,
        const <Color>[
          // v4.12.1 — high-contrast storm valley, not pitch black.
          Color(0xFF0B1017),
          Color(0xFF3A4B63),
          Color(0xFF243638),
          Color(0xFF1B292B),
        ],
      );
      expect(
        MoodTheme.byMood[Mood.ghussa]!.meshColors,
        const <Color>[
          Color(0xFF140709),
          Color(0xFF2B0C10),
          Color(0xFF591618),
          Color(0xFF7A2415),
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
          Color(0xFF1E1B33),
          Color(0xFF3A3357),
          Color(0xFF6B5B8A),
          Color(0xFF2A2547),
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
        // Khush has no overlay PNG (v4.13 — the sunrise is
        // generated artwork), Ghussa has none either (v4.13.1
        // — the volcano is generated artwork), Udaas has none
        // either (v4.13 — the storm valley is generated
        // artwork), and Pareshan has none either (v4.13.4 —
        // the twilight fog forest is generated artwork +
        // painter mist); the rest do.
        if (mood == Mood.khush ||
            mood == Mood.ghussa ||
            mood == Mood.udaas ||
            mood == Mood.pareshan) {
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
      // Khush is generated artwork, no PNG; Ghussa is generated
      // artwork, no PNG; Udaas is generated artwork, no PNG;
      // Pareshan is generated artwork, no PNG; Thaka Hua is
      // generated artwork, no PNG).
      expect(MoodTheme.byMood[Mood.khush]!.ambientOverlay, isNull);
      expect(MoodTheme.byMood[Mood.udaas]!.ambientOverlay, isNull);
      expect(MoodTheme.byMood[Mood.ghussa]!.ambientOverlay, isNull);
      expect(MoodTheme.byMood[Mood.thakaHua]!.ambientOverlay, isNull);
      expect(MoodTheme.byMood[Mood.pareshan]!.ambientOverlay, isNull);
      expect(MoodTheme.byMood[Mood.purSukoon]!.ambientOverlay,
          'assets/overlays/sakura_branch.png');
      // The animated sprites: petals (Pur-Sukoon) only. Khush
      // has none (sun glow + bokeh are pure gradients), Udaas
      // has none (v4.3 — the rain is a CustomPainter field),
      // Ghussa has none (v4.5 — the embers are procedural
      // inside the storm shader), Pareshan has none (the fog
      // is generated artwork + painter mist), and Thaka Hua
      // has none (v4.13.5 — the stars are twinkling painter
      // sparkles + a shooting star).
      expect(MoodTheme.byMood[Mood.udaas]!.ambientSprite, isNull);
      expect(MoodTheme.byMood[Mood.ghussa]!.ambientSprite, isNull);
      // v4.13.5 — no cartoon star sprite: the stars are
      // twinkling painter sparkles + a shooting star.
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

  group('Adaptive contrast (v4.1 — the dark scenes are dark)', () {
    test('light scenes keep dark charcoal text on light glass', () {
      for (final Mood mood in <Mood>[
        Mood.khush,
        // v4.10 — Udaas is a dark scene now (deep rainy twilight),
        // so it left this group.
        // v4.13.4 — Pareshan is a dark scene now (twilight fog
        // forest artwork), so it left this group too.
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
      // v4.12 — Udaas is the third dark scene: crisp luminous
      // off-white (#F2F6FA) text on dark frosted glass (black
      // 0.45 + 1px white 0.22).
      final MoodTheme udaas = MoodTheme.byMood[Mood.udaas]!;
      expect(udaas.isDarkScene, isTrue);
      expect(udaas.textPrimary, const Color(0xFFF2F6FA));
      expect(udaas.textSecondary, const Color(0xC2F2F6FA));
      expect(udaas.textFaint, const Color(0x8CF2F6FA));
      expect(udaas.cardFill, const Color(0x73000000));
      expect(udaas.accent.computeLuminance(), greaterThan(0.3));
      // v4.13.4 — Pareshan is the fourth dark scene: crisp
      // off-white (#F4F1FA) text on dark-violet frosted glass
      // (black 0.40 + 1px white 0.22).
      final MoodTheme pareshan = MoodTheme.byMood[Mood.pareshan]!;
      expect(pareshan.isDarkScene, isTrue);
      expect(pareshan.textPrimary, const Color(0xFFF4F1FA));
      expect(pareshan.textSecondary, const Color(0xC0F4F1FA));
      expect(pareshan.textFaint, const Color(0x8CF4F1FA));
      expect(pareshan.cardFill, const Color(0x66000000));
      expect(pareshan.accent.computeLuminance(), greaterThan(0.3));
    });

    test('lerp blends the text colours and flips the scene flag', () {
      final MoodTheme a = MoodTheme.byMood[Mood.khush]!;
      final MoodTheme b = MoodTheme.byMood[Mood.thakaHua]!;
      final MoodTheme mid = MoodTheme.lerp(a, b, 0.5);
      expect(mid.textPrimary, Color.lerp(a.textPrimary, b.textPrimary, 0.5));
      expect(mid.textFaint, Color.lerp(a.textFaint, b.textFaint, 0.5));
      expect(mid.cardFill, Color.lerp(a.cardFill, b.cardFill, 0.5));
      // The scene flag flips at the midpoint, like the overlay.
      expect(MoodTheme.lerp(a, b, 0.25).isDarkScene, isFalse);
      expect(MoodTheme.lerp(a, b, 0.75).isDarkScene, isTrue);
      // The sprite flips with the same rule — and since
      // v4.4 neither Khush nor Thaka Hua has one, both sides of
      // the lerp are null. Ghussa's sprite is null too since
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
      // either — the fire is the generated artwork + a
      // particle overlay (v4.13.1). Udaas has none either —
      // the storm valley is generated artwork (v4.13).
      // Thaka Hua has none either — the cosmic night is
      // generated artwork (v4.13.5).
      expect(MoodTheme.byMood[Mood.khush]!.ambientOverlay, isNull);
      expect(MoodTheme.byMood[Mood.udaas]!.ambientOverlay, isNull);
      expect(MoodTheme.byMood[Mood.ghussa]!.ambientOverlay, isNull);
      expect(MoodTheme.byMood[Mood.thakaHua]!.ambientOverlay, isNull);
      expect(MoodTheme.byMood[Mood.pareshan]!.ambientOverlay, isNull);
      expect(MoodTheme.byMood[Mood.purSukoon]!.ambientOverlay,
          'assets/overlays/sakura_branch.png');
    });

    test('header text is crisp white over the dark scenes', () {
      // The storm valley covers the top of the screen on Udaas,
      // so the header ("Mood Weather", greeting, app-bar icons)
      // is luminous off-white there (#F2F6FA, v4.12) while the
      // rest of the screen keeps luminous off-white on the dark
      // storm valley. Thaka Hua and Ghussa are dark scenes, so
      // their headers are white too; every other mood keeps the
      // dark charcoal header.
      expect(MoodTheme.byMood[Mood.udaas]!.headerTextColor,
          const Color(0xFFF2F6FA));
      // v4.13.5 — Thaka Hua is generated artwork now (deep
      // cosmic night), so its header is luminous silver-white
      // (#F5F3FA).
      expect(MoodTheme.byMood[Mood.thakaHua]!.headerTextColor,
          const Color(0xFFF5F3FA));
      expect(MoodTheme.byMood[Mood.ghussa]!.headerTextColor,
          MoodTheme.paper);
      // v4.13.4 — Pareshan is a dark scene now (twilight fog
      // forest), so its header is crisp off-white (#F4F1FA).
      expect(MoodTheme.byMood[Mood.pareshan]!.headerTextColor,
          const Color(0xFFF4F1FA));
      for (final Mood mood in <Mood>[
        Mood.khush,
        Mood.purSukoon,
      ]) {
        expect(MoodTheme.byMood[mood]!.headerTextColor, MoodTheme.ink);
      }
    });

    test('the bottom nav is solid frosted glass on every mood', () {
      // White 0.60 on light scenes, black 0.60 on the dark
      // scenes — with the BackdropFilter blur, the Ghussa fire
      // glow reads as a warm haze behind the bar, never a wash
      // over the icons. Thaka Hua (v4.13.5) uses dark-obsidian
      // frosted glass black 0.45, so the deep cosmic night
      // shines through cleanly.
      // Udaas (v4.12) uses dark frosted glass black 0.45 so the
      // storm valley shines through cleanly.
      for (final Mood mood in <Mood>[
        Mood.khush,
        Mood.purSukoon,
      ]) {
        expect(MoodTheme.byMood[mood]!.navFill,
            const Color(0x99FFFFFF));
      }
      // v4.13.4 — Pareshan uses dark-violet frosted glass
      // (black 0.40) for the bottom nav, so the twilight fog
      // forest shines through cleanly.
      expect(MoodTheme.byMood[Mood.pareshan]!.navFill,
          const Color(0x66000000));
      expect(MoodTheme.byMood[Mood.ghussa]!.navFill,
          const Color(0x99000000));
      expect(MoodTheme.byMood[Mood.udaas]!.navFill,
          const Color(0x73000000));
      expect(MoodTheme.byMood[Mood.thakaHua]!.navFill,
          const Color(0x73000000));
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
          // Khush's sky is the generated photorealistic sunrise
          // painting (v4.13) — a full-screen Image.asset with a
          // slow breathing zoom; no shader, no code-drawn birds.
          expect(find.byType(Image), findsWidgets);
          expect(
              find.byKey(const ValueKey<String>('khush_sunrise')),
              findsOneWidget);
        } else if (mood == Mood.ghussa) {
          // v4.13.1 — Ghussa's sky is the generated
          // photorealistic volcanic storm-valley painting —
          // a full-screen Image.asset with an intense
          // breathing zoom + wind sway, plus a subtle
          // rising-ember + wind-gust particle overlay
          // (CustomPaint). No shader, no code-drawn flames.
          expect(find.byType(Image), findsWidgets);
          expect(
              find.byKey(const ValueKey<String>('ghussa_artwork')),
              findsOneWidget);
          // The ember/wind overlay paints through a
          // CustomPaint, so the painter must be in the tree.
          expect(find.byType(CustomPaint), findsWidgets);
        } else if (mood == Mood.udaas) {
          // v4.13 — Udaas's sky is the generated photorealistic
          // storm-valley painting — a full-screen Image.asset
          // with a slow breathing zoom, plus a subtle animated
          // rain overlay (CustomPaint) falling below the clouds.
          expect(find.byType(Image), findsWidgets);
          expect(
              find.byKey(const ValueKey<String>('udaas_storm')),
              findsOneWidget);
          // The rain overlay paints through a CustomPaint, so
          // the painter must be in the tree.
          expect(find.byType(CustomPaint), findsWidgets);
        } else {
          // The mood's 3D overlay PNG (and its sprite, where the
          // mood has one) is actually in the tree — the sky is
          // never just the bare gradient.
          expect(find.byType(Image), findsWidgets);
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

  group('Deep Cosmic Night — Thaka Hua (v4.13.5)', () {
    test('Thaka Hua is the obsidian cosmic night, not the old flat purple', () {
      final MoodTheme theme = MoodTheme.byMood[Mood.thakaHua]!;
      expect(theme.gradientTop, const Color(0xFF04040A));
      expect(theme.gradientMiddle, const Color(0xFF120E24));
      expect(theme.gradientBottom, const Color(0xFF1E173B));
      // The mesh gradient is the artwork's static twin, so the
      // fallback (PNG missing) is the same night.
      expect(theme.meshColors.first, const Color(0xFF04040A));
    });

    test('the moon + planet live inside the generated artwork', () {
      final MoodTheme theme = MoodTheme.byMood[Mood.thakaHua]!;
      // No overlay PNGs anymore (v4.13.5) — the crescent moon
      // and the ringed planet are painted inside bg_thaka.png.
      expect(theme.ambientOverlay, isNull);
      expect(theme.ambientPlanet, isNull);
      // No cartoon star sprite — the stars are twinkling
      // painter sparkles + a shooting star.
      expect(theme.ambientSprite, isNull);
      for (final Mood mood in Mood.values) {
        expect(MoodTheme.byMood[mood]!.ambientPlanet, isNull);
      }
    });

    test('the pill + nav use dark-obsidian glass on the dark scenes', () {
      final MoodTheme thaka = MoodTheme.byMood[Mood.thakaHua]!;
      expect(thaka.chipFill, const Color(0x73000000));
      expect(thaka.chipBorder, const Color(0x38FFFFFF));
      expect(thaka.navFill, const Color(0x73000000));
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
      // v4.12 — Udaas uses dark frosted glass (black 0.45 +
      // 1px white 0.22) for the pill and the nav, so the storm
      // valley shines through cleanly.
      final MoodTheme udaas = MoodTheme.byMood[Mood.udaas]!;
      expect(udaas.chipFill, const Color(0x73000000));
      expect(udaas.chipBorder, const Color(0x38FFFFFF));
      expect(udaas.navFill, const Color(0x73000000));
      expect(udaas.navBorder, const Color(0x38FFFFFF));
      for (final Mood mood in <Mood>[
        Mood.khush,
        Mood.purSukoon,
      ]) {
        final MoodTheme theme = MoodTheme.byMood[mood]!;
        expect(theme.chipFill, const Color(0x47FFFFFF));
        expect(theme.chipBorder, const Color(0xBFFFFFFF));
        expect(theme.navBorder, const Color(0xBFFFFFFF));
      }
      // v4.13.4 — Pareshan uses dark-violet frosted glass
      // (black 0.40 + 1px white 0.22) for the pill and the nav.
      final MoodTheme pareshan = MoodTheme.byMood[Mood.pareshan]!;
      expect(pareshan.chipFill, const Color(0x66000000));
      expect(pareshan.chipBorder, const Color(0x38FFFFFF));
      expect(pareshan.navBorder, const Color(0x38FFFFFF));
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

  group('Dramatic Dark Storm — Ghussa (v4.13.1)', () {
    test('Ghussa is the dark crimson storm, not the old pastel pink', () {
      final MoodTheme theme = MoodTheme.byMood[Mood.ghussa]!;
      expect(theme.gradientTop, const Color(0xFF140709));
      expect(theme.gradientMiddle, const Color(0xFF2B0C10));
      expect(theme.gradientBottom, const Color(0xFF591618));
      // The mesh gradient is the artwork's static twin, so the
      // fallback (PNG not yet placed) is the same dark storm.
      expect(theme.meshColors.first, const Color(0xFF140709));
      expect(theme.isDarkScene, isTrue);
    });

    test('Ghussa has no static flame PNG and no ember sprite', () {
      final MoodTheme theme = MoodTheme.byMood[Mood.ghussa]!;
      // The fire glow and the embers are the generated
      // artwork + a lightweight particle overlay — nothing
      // static to wash out, no shader.
      expect(theme.ambientOverlay, isNull);
      expect(theme.ambientSprite, isNull);
    });

    test('Ghussa text is crisp white on dark glass', () {
      final MoodTheme theme = MoodTheme.byMood[Mood.ghussa]!;
      expect(theme.textPrimary, const Color(0xFFFFFFFF));
      expect(theme.textSecondary, const Color(0xFFF5E6E8));
      expect(theme.headerTextColor, MoodTheme.paper);
      // v4.13.1 — dark-crimson frosted glass for the Feeling
      // card: black 0.45 fill + 1px glowing orange-red border.
      expect(theme.cardFill, const Color(0x73000000));
      expect(theme.cardBorder, const Color(0xCCFF6B4A));
    });
  });
}

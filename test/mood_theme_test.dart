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
          Color(0xFFFDE4D2),
          Color(0xFFF7C5A8),
          Color(0xFFF3B59B),
          Color(0xFFF9D9B8),
        ],
      );
      expect(
        MoodTheme.byMood[Mood.udaas]!.meshColors,
        const <Color>[
          Color(0xFFDCE6F2),
          Color(0xFFB8CCE6),
          Color(0xFF9BAED4),
          Color(0xFFC3D2EA),
        ],
      );
      expect(
        MoodTheme.byMood[Mood.ghussa]!.meshColors,
        const <Color>[
          Color(0xFFFAD2CC),
          Color(0xFFF29B8E),
          Color(0xFFD97982),
          Color(0xFFE8A49B),
        ],
      );
      expect(
        MoodTheme.byMood[Mood.thakaHua]!.meshColors,
        const <Color>[
          Color(0xFF2E294E),
          Color(0xFF4A4273),
          Color(0xFF6C6399),
          Color(0xFF3A3460),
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
        expect(theme.ambientOverlay, startsWith('assets/overlays/'));
        expect(theme.ambientOverlay, endsWith('.png'));
        expect(overlays.add(theme.ambientOverlay!), isTrue,
            reason: 'each mood needs its own ambient overlay');
        // The accent must stay readable on the glass, so it is
        // never a near-white.
        expect(theme.accent.computeLuminance(), lessThan(0.55));
      }
      // The exact v4.2 overlay filenames (one per mood).
      expect(MoodTheme.byMood[Mood.khush]!.ambientOverlay,
          'assets/overlays/sun_3d.png');
      expect(MoodTheme.byMood[Mood.udaas]!.ambientOverlay,
          'assets/overlays/storm_clouds.png');
      expect(MoodTheme.byMood[Mood.ghussa]!.ambientOverlay,
          'assets/overlays/flames.png');
      expect(MoodTheme.byMood[Mood.thakaHua]!.ambientOverlay,
          'assets/overlays/moon_3d.png');
      expect(MoodTheme.byMood[Mood.pareshan]!.ambientOverlay,
          'assets/overlays/fog_bank.png');
      expect(MoodTheme.byMood[Mood.purSukoon]!.ambientOverlay,
          'assets/overlays/sakura_branch.png');
      // The animated sprites: rain (Udaas), embers (Ghussa),
      // stars (Thaka Hua), petals (Pur-Sukoon). Khush and
      // Pareshan have none — the sun glow / the fog itself is
      // the whole effect.
      expect(MoodTheme.byMood[Mood.udaas]!.ambientSprite,
          'assets/overlays/sprite_rain.png');
      expect(MoodTheme.byMood[Mood.ghussa]!.ambientSprite,
          'assets/overlays/sprite_ember.png');
      expect(MoodTheme.byMood[Mood.thakaHua]!.ambientSprite,
          'assets/overlays/sprite_star.png');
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

  group('Adaptive contrast (v4.1 — only Thaka Hua is dark)', () {
    test('light scenes keep dark charcoal text on light glass', () {
      for (final Mood mood in <Mood>[
        Mood.khush,
        Mood.udaas,
        Mood.ghussa,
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

    test('the dark scene switches to white text on dark-tinted glass',
        () {
      final MoodTheme theme = MoodTheme.byMood[Mood.thakaHua]!;
      expect(theme.isDarkScene, isTrue);
      expect(theme.textPrimary, MoodTheme.paper);
      expect(theme.textSecondary, MoodTheme.paperSoft);
      expect(theme.textFaint, MoodTheme.paperFaint);
      // Dark-tinted frosted glass: black fill.
      expect(theme.cardFill, const Color(0x40000000));
      // The accent is a brighter cut of the palette on the dark
      // scene, so the nav, rings and bars stay visible on the
      // deep twilight mesh.
      expect(theme.accent.computeLuminance(), greaterThan(0.3));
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
      // The sprite flips with the same rule: Khush has none,
      // Thaka Hua has the star sprite.
      expect(MoodTheme.lerp(a, b, 0.25).ambientSprite, isNull);
      expect(MoodTheme.lerp(a, b, 0.75).ambientSprite,
          'assets/overlays/sprite_star.png');
      final MoodTheme g = MoodTheme.byMood[Mood.ghussa]!;
      expect(MoodTheme.lerp(g, a, 0.25).ambientSprite,
          'assets/overlays/sprite_ember.png');
    });
  });

  group('Ambient overlay assets (v4.2 — 3D PNGs, no flat vectors)', () {
    test('each mood maps to its realistic 3D overlay file', () {
      expect(MoodTheme.byMood[Mood.khush]!.ambientOverlay,
          'assets/overlays/sun_3d.png');
      expect(MoodTheme.byMood[Mood.udaas]!.ambientOverlay,
          'assets/overlays/storm_clouds.png');
      expect(MoodTheme.byMood[Mood.ghussa]!.ambientOverlay,
          'assets/overlays/flames.png');
      expect(MoodTheme.byMood[Mood.thakaHua]!.ambientOverlay,
          'assets/overlays/moon_3d.png');
      expect(MoodTheme.byMood[Mood.pareshan]!.ambientOverlay,
          'assets/overlays/fog_bank.png');
      expect(MoodTheme.byMood[Mood.purSukoon]!.ambientOverlay,
          'assets/overlays/sakura_branch.png');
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
        // The mood's 3D overlay PNG (and its sprite, where the
        // mood has one) is actually in the tree — the sky is
        // never just the bare gradient.
        expect(find.byType(Image), findsWidgets);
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
}

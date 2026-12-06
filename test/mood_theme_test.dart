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

  group('MoodTheme mesh colours (v3.1 spec)', () {
    test('each mood maps to its exact spec mesh gradient', () {
      expect(
        MoodTheme.byMood[Mood.khush]!.meshColors,
        const <Color>[
          Color(0xFFFDE4D2),
          Color(0xFFF7C5A8),
          Color(0xFFE8B4B8),
          Color(0xFFF2B880),
        ],
      );
      expect(
        MoodTheme.byMood[Mood.udaas]!.meshColors,
        const <Color>[
          Color(0xFFDCE6F2),
          Color(0xFFB5C7E3),
          Color(0xFF9EA8C9),
          Color(0xFFC7D3EA),
        ],
      );
      expect(
        MoodTheme.byMood[Mood.ghussa]!.meshColors,
        const <Color>[
          Color(0xFFFAD2CC),
          Color(0xFFF29B8E),
          Color(0xFFC97B84),
          Color(0xFFE8A49B),
        ],
      );
      expect(
        MoodTheme.byMood[Mood.thakaHua]!.meshColors,
        const <Color>[
          Color(0xFFD5D0E5),
          Color(0xFFA39BC2),
          Color(0xFF7A7299),
          Color(0xFFB7B0D4),
        ],
      );
      expect(
        MoodTheme.byMood[Mood.pareshan]!.meshColors,
        const <Color>[
          Color(0xFFE5D9F2),
          Color(0xFFC3B1E1),
          Color(0xFF9A86BD),
          Color(0xFFD5C6EC),
        ],
      );
      expect(
        MoodTheme.byMood[Mood.purSukoon]!.meshColors,
        const <Color>[
          Color(0xFFF8E1E7),
          Color(0xFFE6BCCD),
          Color(0xFFC49BB0),
          Color(0xFFEFD2DC),
        ],
      );
    });

    test('every mood has a distinct ambient Lottie and a readable accent',
        () {
      final Set<String> lotties = <String>{};
      for (final Mood mood in Mood.values) {
        final MoodTheme theme = MoodTheme.byMood[mood]!;
        expect(theme.ambientLottie, startsWith('assets/lottie/'));
        expect(theme.ambientLottie, endsWith('.json'));
        expect(lotties.add(theme.ambientLottie), isTrue,
            reason: 'each mood needs its own ambient animation');
        // The accent must stay readable on the glass, so it is
        // never a near-white.
        expect(theme.accent.computeLuminance(), lessThan(0.55));
      }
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

  group('Adaptive contrast (v4 — dark video scenes)', () {
    test('light scenes keep dark charcoal text on light glass', () {
      for (final Mood mood in <Mood>[Mood.khush, Mood.purSukoon]) {
        final MoodTheme theme = MoodTheme.byMood[mood]!;
        expect(theme.isDarkScene, isFalse);
        expect(theme.textPrimary, MoodTheme.ink);
        expect(theme.textSecondary, MoodTheme.inkSoft);
        expect(theme.textFaint, MoodTheme.inkFaint);
        // Light frosted glass: white fill.
        expect(theme.cardFill, const Color(0x47FFFFFF));
      }
    });

    test('dark scenes switch to white text on dark-tinted glass', () {
      for (final Mood mood in <Mood>[
        Mood.udaas,
        Mood.ghussa,
        Mood.thakaHua,
        Mood.pareshan,
      ]) {
        final MoodTheme theme = MoodTheme.byMood[mood]!;
        expect(theme.isDarkScene, isTrue);
        expect(theme.textPrimary, MoodTheme.paper);
        expect(theme.textSecondary, MoodTheme.paperSoft);
        expect(theme.textFaint, MoodTheme.paperFaint);
        // Dark-tinted frosted glass: black fill.
        expect(theme.cardFill, const Color(0x40000000));
        // The accent is a brighter cut of the palette on dark
        // scenes, so the nav, rings and bars stay visible on
        // dark video.
        expect(theme.accent.computeLuminance(), greaterThan(0.3));
      }
    });

    test('lerp blends the text colours and flips the scene flag', () {
      final MoodTheme a = MoodTheme.byMood[Mood.khush]!;
      final MoodTheme b = MoodTheme.byMood[Mood.udaas]!;
      final MoodTheme mid = MoodTheme.lerp(a, b, 0.5);
      expect(mid.textPrimary, Color.lerp(a.textPrimary, b.textPrimary, 0.5));
      expect(mid.textFaint, Color.lerp(a.textFaint, b.textFaint, 0.5));
      expect(mid.cardFill, Color.lerp(a.cardFill, b.cardFill, 0.5));
      // The scene flag flips at the midpoint, like the Lottie.
      expect(MoodTheme.lerp(a, b, 0.25).isDarkScene, isFalse);
      expect(MoodTheme.lerp(a, b, 0.75).isDarkScene, isTrue);
    });
  });

  group('Live video assets (v4)', () {
    test('each mood maps to its 9:16 video loop', () {
      expect(Mood.khush.videoAsset, 'assets/videos/mood_khush.mp4');
      expect(Mood.udaas.videoAsset, 'assets/videos/mood_udaas.mp4');
      expect(Mood.ghussa.videoAsset, 'assets/videos/mood_ghussa.mp4');
      expect(Mood.thakaHua.videoAsset, 'assets/videos/mood_thaka.mp4');
      expect(Mood.pareshan.videoAsset, 'assets/videos/mood_pareshan.mp4');
      expect(Mood.purSukoon.videoAsset, 'assets/videos/mood_sukoon.mp4');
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
    testWidgets('renders the mood animation (or its glow) without error',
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
        // The Lottie composition loads asynchronously; pump past
        // the load. The animation repeats forever, so use bounded
        // pumps, never pumpAndSettle.
        await tester.pump(const Duration(milliseconds: 200));
        await tester.pump(const Duration(milliseconds: 200));
        expect(tester.takeException(), isNull);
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

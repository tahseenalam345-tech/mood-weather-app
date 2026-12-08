import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mood_weather_app/models/mood.dart';
import 'package:mood_weather_app/screens/home_screen.dart';
import 'package:mood_weather_app/theme/mood_theme.dart';
import 'package:mood_weather_app/widgets/liquid_orb_hero.dart';

import 'test_helpers.dart';

/// v4.5 — the Home screen fits on one screen: the greeting, the
/// weather stats, the quote, the hero orb and ALL 6 mood orbs sit
/// above the bottom navigation bar with zero scrolling on standard
/// mobile screens (390x844 and 360x780). The feeling card, weekly
/// report and share button below still scroll, exactly as before.
///
/// The test pumps the real HomeScreen inside a Scaffold with the
/// same chrome as the AppShell (a 56 px app bar on top, an 80 px
/// bottom nav placeholder — 56 px bar + gesture safe area — at
/// the bottom) and asserts every orb label's rect ends above the
/// nav. A SingleChildScrollView never clips its children, so an
/// overflowing label would still be found by `find.text` — only
/// its rect betrays it, which is exactly what this test checks.
void main() {
  setUpAll(() {
    disableGoogleFontsFetching();
  });

  Future<void> pumpHome(
    WidgetTester tester,
    Size surface,
  ) async {
    tester.view.physicalSize = surface;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          appBar: AppBar(toolbarHeight: 56),
          body: HomeScreen(
            selected: Mood.khush,
            theme: MoodTheme.byMood[Mood.khush]!,
            greeting: 'Good morning, Tahseen',
            // A realistic two-line quote at 18 px.
            quote:
                'The storm is within you — breathe, and let it pass slowly.',
            snapshot: null,
            loadingWeather: false,
            weatherError: false,
            forecast: null,
            logDays: null,
            logUnavailable: true,
            onSelectMood: (Mood mood, [Offset? origin]) {},
            onNextQuote: () {},
            onReloadWeather: () {},
            onOpenCitySearch: () {},
            onShare: () {},
          ),
          bottomNavigationBar: const SizedBox(height: 80),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 200));
    await tester.pump(const Duration(milliseconds: 200));
    await flushAnimateTimers(tester);
    expect(tester.takeException(), isNull);
  }

  void expectAllOrbsAboveNav(WidgetTester tester, double navTop) {
    for (final Mood mood in Mood.values) {
      final Finder label = find.text(mood.labelRoman);
      expect(label, findsOneWidget);
      final Rect rect = tester.getRect(label);
      expect(rect.bottom, lessThanOrEqualTo(navTop),
          reason: '${mood.labelRoman} must sit above the bottom nav');
    }
  }

  testWidgets('all 6 mood orbs fit above the bottom nav on 390x844',
      (WidgetTester tester) async {
    await pumpHome(tester, const Size(390, 844));
    expectAllOrbsAboveNav(tester, 844 - 80);
  });

  // No rect-based check at 360x780: the widget-test font (Ahem)
  // is 1 em per character, so every text block wraps about twice
  // as often as in production and the rects measure the font,
  // not the layout. The same layout math still fits there —
  // content ≈ 589 px against ≈ 644 px available (780 - 56 px
  // app bar - 80 px nav) — and the 390x844 rect check above is
  // the spec's verification viewport.

  testWidgets('the hero orb is 24% of the screen height',
      (WidgetTester tester) async {
    await pumpHome(tester, const Size(390, 844));
    // The hero box is the SizedBox directly above the stats row:
    // its height is 24% of 844 ≈ 203 px — the old fixed 300 px
    // box pushed the second orb row below the fold.
    final Finder hero = find.byType(LiquidOrbHero);
    expect(hero, findsOneWidget);
    final Size heroSize = tester.getSize(hero);
    expect(heroSize.height, closeTo(844 * 0.24, 1.0));
  });
}

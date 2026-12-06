import 'package:flutter_animate/flutter_animate.dart';
import 'package:material_ui/material_ui.dart';

import '../models/mood.dart';
import '../theme/mood_theme.dart';

/// The big 3D liquid orb hero (v3.1 — one tinted variation per mood).
///
/// Each mood has its own 3D liquid splash in `assets/images/` (for
/// example `hero_khush.png`): golden peach for Khush, misty blue for Udaas, coral for
/// Ghussa, twilight indigo for Thaka Hua, violet for Pareshan,
/// pastel rose for Pur-Sukoon. Switching moods cross-fades the hero
/// over 600 ms, on the same beat as the mesh gradient morph.
///
/// Fallback chain, so the app never shows a broken image: the
/// mood's variation → the original `hero_liquid_orb.png` → a
/// gradient glass orb. The first two steps only trigger on a fresh
/// pull before the delivered asset files are placed.
class LiquidOrbHero extends StatelessWidget {
  const LiquidOrbHero({
    super.key,
    required this.mood,
    required this.theme,
    this.chip,
  });

  final Mood mood;
  final MoodTheme theme;

  /// Live-weather chip, shown overlapping the orb's bottom-right.
  final Widget? chip;

  /// The hero image for [mood], with the fallback chain applied.
  Widget _heroImage(Mood mood) {
    return Image.asset(
      mood.heroAsset,
      height: 260,
      fit: BoxFit.contain,
      errorBuilder: (context, error, stackTrace) => Image.asset(
        'assets/images/hero_liquid_orb.png',
        height: 260,
        fit: BoxFit.contain,
        errorBuilder: (context, error, stackTrace) =>
            _FallbackOrb(theme: theme),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 320,
      height: 300,
      child: Stack(
        alignment: Alignment.center,
        children: [
          // Soft glow behind the orb, tinted by the mood.
          AnimatedContainer(
            duration: const Duration(milliseconds: 600),
            curve: Curves.easeInOut,
            width: 260,
            height: 260,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: RadialGradient(
                colors: [
                  theme.orbGlow.withValues(alpha: 0.45),
                  theme.orbGlow.withValues(alpha: 0.0),
                ],
              ),
            ),
          ),
          // The real 3D liquid orb for this mood, floating on
          // three axes at once (v4.1, verified v4.3 — a probe
          // test pumps the hero and asserts the transforms
          // actually change over time): gentle vertical drift,
          // breathing scale, and a very slight rotation tilt —
          // plus a cross-fade + scale when the mood changes.
          // NOTE: flutter_animate's rotate() takes TURNS, not
          // radians (it multiplies by 2*pi), so ±0.03 rad of
          // tilt is ±0.0048 turns — the old ±0.03 value tilted
          // the orb ±10.8°, six times too far.
          AnimatedSwitcher(
            duration: const Duration(milliseconds: 600),
            switchInCurve: Curves.easeInOut,
            switchOutCurve: Curves.easeInOut,
            transitionBuilder: (child, animation) => FadeTransition(
              opacity: animation,
              child: ScaleTransition(
                scale: animation.drive(
                  Tween<double>(begin: 0.96, end: 1.0).chain(
                    CurveTween(curve: Curves.easeOut),
                  ),
                ),
                child: child,
              ),
            ),
            child: KeyedSubtree(
              key: ValueKey<String>(mood.heroAsset),
              child: _heroImage(mood),
            ),
          )
              .animate(onPlay: (controller) => controller.repeat(reverse: true))
              .moveY(
                begin: -6,
                end: 6,
                duration: 3500.ms,
                curve: Curves.easeInOut,
              )
              .scaleXY(
                begin: 0.97,
                end: 1.03,
                duration: 4000.ms,
                curve: Curves.easeInOut,
              )
              .rotate(
                begin: -0.0048,
                end: 0.0048,
                duration: 4000.ms,
                curve: Curves.easeInOut,
              ),
          // Live-weather chip overlapping the bottom-right.
          if (chip != null)
            Positioned(
              right: 8,
              bottom: 18,
              child: chip!,
            ),
        ],
      ),
    );
  }
}

/// Gradient glass orb shown only when the hero PNG is missing (a
/// fresh pull before the delivered asset files are placed). Keeps the
/// home screen usable instead of a broken image.
class _FallbackOrb extends StatelessWidget {
  const _FallbackOrb({required this.theme});

  final MoodTheme theme;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 216,
      height: 216,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: RadialGradient(
          center: const Alignment(-0.35, -0.45),
          radius: 1.0,
          colors: [
            Colors.white.withValues(alpha: 0.85),
            theme.orbGlow.withValues(alpha: 0.55),
            theme.orbBase.withValues(alpha: 0.35),
            theme.orbBase.withValues(alpha: 0.15),
          ],
          stops: const [0.0, 0.35, 0.7, 1.0],
        ),
        border: Border.all(
          color: Colors.white.withValues(alpha: 0.65),
          width: 1.5,
        ),
        boxShadow: [
          BoxShadow(
            color: theme.orbGlow.withValues(alpha: 0.35),
            blurRadius: 36,
            spreadRadius: 2,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: Stack(
        children: [
          Positioned(
            top: 30,
            left: 40,
            child: Transform.rotate(
              angle: -0.5,
              child: Container(
                width: 74,
                height: 34,
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.85),
                  borderRadius: BorderRadius.circular(17),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

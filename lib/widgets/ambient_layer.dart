import 'package:lottie/lottie.dart';
import 'package:material_ui/material_ui.dart';

import '../models/mood.dart';
import '../theme/mood_theme.dart';

/// Ambient mood layer (v4.1) — the living sky behind the glass.
///
/// A real transparent Lottie animation per mood (Meteocons, MIT —
/// two recolored to match the mood: the embers are warmed to
/// orange/gold, the sakura pollen + foliage to pink) plus a soft
/// radial glow, placed in a non-interactive [IgnorePointer] layer
/// behind the glass cards. Nothing here is drawn with CustomPainter
/// or flat Material icons, and nothing is a video:
///
/// * Khush — a glowing sun (clear-day) in the top-right corner +
///   a soft radial lens flare (a blurred radial gradient, never a
///   hard yellow circle).
/// * Udaas — falling rain (rain) at the top edge: clouds on top,
///   soft raindrops falling below. The lightning glow pulse lives
///   in [LiveAtmosphereBackground] as a periodic screen flash.
/// * Ghussa — wind swirls (wind) layered under rising glowing
///   fire embers (smoke-particles, recolored warm orange/gold)
///   along the bottom edges.
/// * Thaka Hua — a glowing crescent moon with twinkling stars and
///   an occasional shooting star (falling-stars) in the top-left
///   corner, against the deep twilight mesh.
/// * Pareshan — drifting fog banks (fog) across the whole
///   background, so the dhundh floats gently behind the glass.
/// * Pur-Sukoon — a cherry-blossom branch (pollen-tree, recolored
///   pink) in the top corner with soft pink petals drifting
///   across the screen in a breeze.
///
/// Each mood's animation is positioned where its weather belongs
/// (corner, top edge, bottom edge, or full background) and
/// cross-fades over 600 ms when the mood changes, on the same beat
/// as the mesh gradient. When a Lottie asset is missing (a fresh
/// pull), [Lottie]'s errorBuilder leaves just the soft glow, so the
/// app still runs.
class AmbientLayer extends StatelessWidget {
  const AmbientLayer({
    super.key,
    required this.mood,
    required this.theme,
  });

  final Mood mood;
  final MoodTheme theme;

  /// Builds one Lottie asset, cross-fading on mood change. The
  /// [key] is the asset path, so a mood change swaps the
  /// composition instead of reusing the old one.
  Widget _lottie(String asset, {double opacity = 0.55, BoxFit fit = BoxFit.contain}) {
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 600),
      switchInCurve: Curves.easeInOut,
      switchOutCurve: Curves.easeInOut,
      transitionBuilder: (child, animation) =>
          FadeTransition(opacity: animation, child: child),
      child: Opacity(
        key: ValueKey<String>(asset),
        opacity: opacity,
        child: Lottie.asset(
          asset,
          repeat: true,
          fit: fit,
          errorBuilder: (context, error, stackTrace) =>
              const SizedBox.shrink(),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final Size screen = MediaQuery.sizeOf(context);
    final double w = screen.width;
    final double h = screen.height;

    // Where this mood's animation lives. A square box (the
    // Meteocons compositions are 128x128) sized to the screen
    // and tucked into the corner / edge its weather belongs to.
    // Pareshan's fog is the exception: it covers the whole
    // background, so it gets a full-screen box with cover fit.
    double size;
    double? top;
    double? bottom;
    double? left;
    double? right;
    BoxFit fit = BoxFit.contain;
    double opacity = 0.55;

    switch (mood) {
      case Mood.khush:
        // Sun rays / golden light flare, top-right corner.
        size = (w * 0.62).clamp(220.0, 320.0);
        top = -size * 0.08;
        right = -size * 0.12;
        break;
      case Mood.udaas:
        // Rain clouds at the top edge, drops falling below.
        size = (w * 0.9).clamp(280.0, 420.0);
        top = 0;
        left = (w - size) / 2;
        break;
      case Mood.ghussa:
        // Wind swirls + rising embers along the bottom edges.
        size = (w * 0.9).clamp(280.0, 420.0);
        bottom = -size * 0.18;
        left = (w - size) / 2;
        break;
      case Mood.thakaHua:
        // Crescent moon + twinkling / shooting stars, top-left.
        size = (w * 0.72).clamp(240.0, 360.0);
        top = -size * 0.06;
        left = -size * 0.1;
        break;
      case Mood.pareshan:
        // Drifting fog / mist across the whole background.
        size = w;
        top = 0;
        left = 0;
        fit = BoxFit.cover;
        opacity = 0.5;
        break;
      case Mood.purSukoon:
        // Cherry-blossom branch in the top corner, petals
        // drifting across the screen.
        size = (w * 0.78).clamp(260.0, 380.0);
        top = -size * 0.1;
        right = -size * 0.14;
        break;
    }

    // Soft radial glow — the lens flare for Khush, the ember glow
    // for Ghussa (low, warm), the mist glow for the others. A
    // blurred radial gradient, never a hard disc.
    final double glowSize = (w * 0.86).clamp(240.0, 360.0);
    final double glowTop =
        mood == Mood.ghussa ? h - glowSize - 40 : 24.0;
    final double glowLeft = (w - glowSize) / 2;

    return IgnorePointer(
      child: Stack(
        children: [
          Positioned(
            top: glowTop,
            left: glowLeft,
            width: glowSize,
            height: glowSize,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 600),
              curve: Curves.easeInOut,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: RadialGradient(
                  colors: [
                    theme.orbGlow.withValues(alpha: 0.38),
                    theme.orbGlow.withValues(alpha: 0.12),
                    theme.orbGlow.withValues(alpha: 0.0),
                  ],
                  stops: const [0.0, 0.55, 1.0],
                ),
              ),
            ),
          ),
          // The mood's real animation. Ghussa layers a second
          // Lottie (wind swirls) under the embers in the same box.
          if (mood == Mood.pareshan)
            Positioned.fill(
              child: _lottie(theme.ambientLottie,
                  opacity: opacity, fit: fit),
            )
          else
            Positioned(
              top: top,
              bottom: bottom,
              left: left,
              right: right,
              width: size,
              height: size,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  if (theme.ambientLottieSecondary != null)
                    _lottie(theme.ambientLottieSecondary!),
                  _lottie(theme.ambientLottie, opacity: opacity),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

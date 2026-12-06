import 'package:lottie/lottie.dart';
import 'package:material_ui/material_ui.dart';

import '../models/mood.dart';
import '../theme/mood_theme.dart';

/// Ambient mood layer (v3.1) — the living sky behind the glass.
///
/// A real Lottie animation per mood (Meteocons, MIT) plus a soft
/// radial glow, placed in a non-interactive [IgnorePointer] layer
/// behind the glass cards. Nothing here is drawn with CustomPainter
/// or flat Material icons:
///
/// * Khush — a glowing sun (clear-day) + a soft radial lens flare
///   (a blurred radial gradient, never a hard yellow circle).
/// * Udaas — falling rain (rain) + soft cool mist glow.
/// * Ghussa — a storm cloud with lightning (thunderstorms) + ember
///   glow.
/// * Thaka Hua — a glowing moon (clear-night) + faint star glow;
///   the twinkling stars themselves live in the particle canvas.
/// * Pareshan — drifting fog banks (fog) + soft lilac mist.
/// * Pur-Sukoon — drifting pollen and a soft flower
///   (pollen-flower) + pearlescent pink glow.
///
/// The whole layer cross-fades over 600 ms when the mood changes,
/// on the same beat as the mesh gradient. When a Lottie asset is
/// missing (a fresh pull), [Lottie]'s errorBuilder leaves just the
/// soft glow, so the app still runs.
///
/// v4: the live video atmosphere only layers this where the
/// animation complements the video — Thaka Hua (the starry video
/// has no moon), Pareshan (fog over mist), Pur-Sukoon (pollen over
/// roses). Khush, Udaas and Ghussa hide it: their videos already
/// carry the sunlight, rain and fire.
class AmbientLayer extends StatelessWidget {
  const AmbientLayer({
    super.key,
    required this.mood,
    required this.theme,
  });

  final Mood mood;
  final MoodTheme theme;

  @override
  Widget build(BuildContext context) {
    final Size screen = MediaQuery.sizeOf(context);
    // The celestial element sits behind the hero orb, large and
    // soft — an ambient halo, not a UI icon.
    final double size = (screen.width * 0.86).clamp(240.0, 360.0);

    return IgnorePointer(
      child: Stack(
        children: [
          // Soft radial glow — the lens flare for Khush, the mist
          // glow for the others. A blurred radial gradient, never
          // a hard disc.
          Positioned(
            top: 24,
            left: (screen.width - size) / 2,
            width: size,
            height: size,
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
          // The mood's real animation, cross-fading on mood change.
          Positioned(
            top: 40,
            left: (screen.width - size) / 2,
            width: size,
            height: size,
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 600),
              switchInCurve: Curves.easeInOut,
              switchOutCurve: Curves.easeInOut,
              transitionBuilder: (child, animation) =>
                  FadeTransition(opacity: animation, child: child),
              child: Opacity(
                key: ValueKey<String>(theme.ambientLottie),
                opacity: 0.55,
                child: Lottie.asset(
                  theme.ambientLottie,
                  repeat: true,
                  fit: BoxFit.contain,
                  errorBuilder: (context, error, stackTrace) =>
                      const SizedBox.shrink(),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

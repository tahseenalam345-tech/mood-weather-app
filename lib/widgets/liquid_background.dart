import 'package:material_ui/material_ui.dart';

import '../models/mood.dart';
import '../theme/mood_theme.dart';
import 'weather_canvas.dart';

/// Full-screen liquid background (v2 — mockup-faithful).
///
/// The gradient, the large translucent blobs and the small glass
/// bubbles all morph smoothly (~900 ms) whenever the mood theme
/// changes, through AnimatedContainer decoration interpolation. The
/// animated weather (rain, sun, stars, …) is painted by
/// [WeatherCanvas] between the blobs and the content, and cross-fades
/// on the same 900 ms beat. The canvas also handles taps on the open
/// sky (Phase 4 ripples); interactive content above hit-tests first,
/// so buttons, orbs and the quote keep working exactly as before.
class LiquidBackground extends StatelessWidget {
  const LiquidBackground({
    super.key,
    required this.mood,
    required this.theme,
    required this.child,
  });

  final Mood mood;
  final MoodTheme theme;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return AnimatedContainer(
      duration: const Duration(milliseconds: 900),
      curve: Curves.easeInOut,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            theme.gradientTop,
            theme.gradientMiddle,
            theme.gradientBottom,
          ],
          stops: const [0.0, 0.55, 1.0],
        ),
      ),
      child: Stack(
        children: [
          // Big translucent liquid blob, top right.
          Positioned(
            top: -70,
            right: -90,
            child: _Blob(size: 340, color: theme.blobOne),
          ),
          // Second blob, bottom left.
          Positioned(
            bottom: -110,
            left: -100,
            child: _Blob(size: 380, color: theme.blobTwo),
          ),
          // Third blob, centre left — gives the gradient its liquid
          // depth in the middle of the screen.
          Positioned(
            top: 320,
            left: -140,
            child: _Blob(size: 280, color: theme.blobOne),
          ),
          // Small glass bubbles scattered over the gradient, as in
          // the mockup. They morph colour with the theme.
          const _GlassBubble(top: 96, left: 18, size: 46, opacity: 0.50),
          const _GlassBubble(top: 148, right: 26, size: 28, opacity: 0.45),
          const _GlassBubble(top: 330, left: 10, size: 22, opacity: 0.40),
          const _GlassBubble(top: 470, right: 16, size: 38, opacity: 0.50),
          const _GlassBubble(top: 640, left: 24, size: 26, opacity: 0.40),
          const _GlassBubble(top: 60, right: 96, size: 16, opacity: 0.45),
          const _GlassBubble(top: 250, right: 60, size: 18, opacity: 0.35),
          const _GlassBubble(top: 560, left: 64, size: 20, opacity: 0.35),
          // Animated weather particles; taps on the open sky spawn a
          // ripple (Phase 4), while the content above stays fully
          // interactive — it hit-tests first.
          Positioned.fill(
            child: WeatherCanvas(mood: mood, theme: theme),
          ),
          child,
        ],
      ),
    );
  }
}

class _Blob extends StatelessWidget {
  const _Blob({required this.size, required this.color});

  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return AnimatedContainer(
      duration: const Duration(milliseconds: 900),
      curve: Curves.easeInOut,
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: RadialGradient(
          colors: [
            color.withValues(alpha: 0.55),
            color.withValues(alpha: 0.0),
          ],
        ),
      ),
    );
  }
}

/// A small glass bubble: a translucent sphere with a bright rim and
/// a specular highlight, as in the liquid mockup.
class _GlassBubble extends StatelessWidget {
  const _GlassBubble({
    this.top,
    this.left,
    this.right,
    required this.size,
    required this.opacity,
  });

  final double? top;
  final double? left;
  final double? right;
  final double size;
  final double opacity;

  @override
  Widget build(BuildContext context) {
    return Positioned(
      top: top,
      left: left,
      right: right,
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: RadialGradient(
            center: const Alignment(-0.35, -0.4),
            radius: 0.9,
            colors: [
              Colors.white.withValues(alpha: 0.75 * opacity),
              Colors.white.withValues(alpha: 0.12 * opacity),
              Colors.white.withValues(alpha: 0.05 * opacity),
            ],
            stops: const [0.0, 0.35, 1.0],
          ),
          border: Border.all(
            color: Colors.white.withValues(alpha: 0.55 * opacity),
            width: 1,
          ),
        ),
        child: Stack(
          children: [
            Positioned(
              top: size * 0.14,
              left: size * 0.18,
              child: Container(
                width: size * 0.32,
                height: size * 0.16,
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.8 * opacity),
                  borderRadius: BorderRadius.circular(size * 0.08),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

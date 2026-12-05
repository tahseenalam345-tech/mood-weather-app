import 'package:material_ui/material_ui.dart';

import '../models/mood.dart';
import '../theme/mood_theme.dart';
import 'weather_canvas.dart';

/// Full-screen liquid background. The gradient and the two translucent
/// blobs morph smoothly (~900 ms) whenever the mood theme changes,
/// through AnimatedContainer decoration interpolation. The animated
/// weather (rain, sun, stars, …) is painted by [WeatherCanvas] between
/// the blobs and the content, and cross-fades on the same 900 ms beat.
/// The canvas also handles taps on the open sky (Phase 4 ripples);
/// interactive content above hit-tests first, so buttons, orbs and the
/// quote keep working exactly as before.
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

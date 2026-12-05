import 'package:material_ui/material_ui.dart';

import '../theme/mood_theme.dart';

/// Full-screen liquid background. The gradient and the two translucent
/// blobs morph smoothly (~900 ms) whenever the mood theme changes,
/// through AnimatedContainer decoration interpolation.
/// Particle weather (rain, sun, stars, …) arrives in Phase 2.
class LiquidBackground extends StatelessWidget {
  const LiquidBackground({
    super.key,
    required this.theme,
    required this.child,
  });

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

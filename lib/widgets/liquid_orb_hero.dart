import 'package:material_ui/material_ui.dart';

import '../models/mood.dart';
import '../theme/mood_theme.dart';

/// The big glossy liquid orb hero (v2 — mockup centrepiece).
///
/// A large glass bubble: layered radial gradients for the liquid
/// refraction, a bright specular highlight, a rim light, and small
/// satellite bubbles attached at the edges — as in the approved
/// liquid mockup. The mood icon is NOT drawn inside (the mockup orb
/// is pure liquid); the mood shows through the orb colours and the
/// weather particles behind it. An optional [chip] (the live-weather
/// chip) overlaps the orb's bottom-right corner, as in the mockup.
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

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 320,
      height: 300,
      child: Stack(
        alignment: Alignment.center,
        children: [
          // Soft glow behind the orb.
          AnimatedContainer(
            duration: const Duration(milliseconds: 900),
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
          // Main glass sphere.
          AnimatedContainer(
            duration: const Duration(milliseconds: 900),
            curve: Curves.easeInOut,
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
          ),
          // Inner liquid swirl — a second, offset sphere for depth.
          Positioned(
            top: 62,
            left: 78,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 900),
              curve: Curves.easeInOut,
              width: 150,
              height: 150,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: RadialGradient(
                  center: const Alignment(0.3, 0.4),
                  radius: 0.9,
                  colors: [
                    theme.orbBase.withValues(alpha: 0.0),
                    theme.orbGlow.withValues(alpha: 0.35),
                    theme.orbBase.withValues(alpha: 0.55),
                  ],
                  stops: const [0.0, 0.5, 1.0],
                ),
              ),
            ),
          ),
          // Bright specular highlight, top-left.
          Positioned(
            top: 48,
            left: 84,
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
          // Small bright dot highlight.
          Positioned(
            top: 96,
            left: 96,
            child: Container(
              width: 14,
              height: 14,
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.9),
                shape: BoxShape.circle,
              ),
            ),
          ),
          // Satellite bubbles attached to the orb.
          const _SatelliteBubble(top: 44, right: 62, size: 34),
          const _SatelliteBubble(top: 96, right: 38, size: 22),
          const _SatelliteBubble(top: 210, left: 56, size: 26),
          const _SatelliteBubble(top: 238, left: 92, size: 16),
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

/// A small glass bubble attached to the hero orb.
class _SatelliteBubble extends StatelessWidget {
  const _SatelliteBubble({
    required this.top,
    this.left,
    this.right,
    required this.size,
  });

  final double top;
  final double? left;
  final double? right;
  final double size;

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
              Colors.white.withValues(alpha: 0.85),
              Colors.white.withValues(alpha: 0.18),
              Colors.white.withValues(alpha: 0.08),
            ],
            stops: const [0.0, 0.35, 1.0],
          ),
          border: Border.all(
            color: Colors.white.withValues(alpha: 0.6),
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
                  color: Colors.white.withValues(alpha: 0.85),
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

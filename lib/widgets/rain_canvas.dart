import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

/// Animated falling rain (v4.3) — the Udaas rain field.
///
/// The v4.2 rain sprites (10x68 px PNGs) were too faint and small
/// to see on the misty-blue sky, so the rain is now drawn: ~44
/// continuous angled translucent streaks falling smoothly from
/// inside the clouds down across the entire screen. The user
/// explicitly authorised CustomPainter for this rain (the one
/// drawn element in the app — everything else stays 3D PNGs and
/// gradients).
///
/// Each streak is deterministic (seeded per index), so the field
/// never jumps on a rebuild: [time] is the ambient layer's 60 s
/// clock (0..1), a streak crosses the screen in ~0.9–1.3 s, and
/// the whole field is angled ~9° off vertical, drifting with the
/// wind. Streaks are drawn with a linear-gradient shader — a
/// bright head fading to a transparent tail — so they read as
/// real rain, not hard lines.
class RainCanvas extends StatelessWidget {
  const RainCanvas({super.key, required this.time});

  /// Ambient clock, 0..1 per 60 s loop.
  final double time;

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      painter: RainPainter(time: time),
    );
  }
}

/// The rain field itself — unit-testable like [RipplePainter]:
/// paint it to a PictureRecorder at several times and it must
/// never throw.
class RainPainter extends CustomPainter {
  RainPainter({required this.time}) : _streaks = _buildStreaks();

  /// Ambient clock, 0..1 per 60 s loop.
  final double time;

  /// How many streaks fill the screen.
  static const int streakCount = 44;

  /// Diagonal drift: how far a streak moves sideways per pixel
  /// it falls (~9° off vertical).
  static const double driftX = 0.16;

  final List<_RainStreak> _streaks;

  static List<_RainStreak> _buildStreaks() {
    final math.Random rand = math.Random(20261206);
    return List<_RainStreak>.generate(streakCount, (i) {
      return _RainStreak(
        x: rand.nextDouble(),
        phase: rand.nextDouble(),
        // Cycles per 60 s clock: a streak crosses the screen in
        // ~0.9–1.3 s.
        speed: 46 + rand.nextDouble() * 22,
        length: 64 + rand.nextDouble() * 56,
        width: 1.4 + rand.nextDouble() * 1.2,
        opacity: 0.35 + rand.nextDouble() * 0.4,
      );
    });
  }

  @override
  void paint(Canvas canvas, Size size) {
    final double w = size.width;
    final double h = size.height;
    for (final _RainStreak streak in _streaks) {
      final double progress = (time * streak.speed + streak.phase) % 1.0;
      final double headY = progress * (h + 240) - 120;
      final double headX = streak.x * w + headY * driftX;
      final double tailY = headY - streak.length;
      final double tailX = headX - streak.length * driftX;
      final Paint paint = Paint()
        ..shader = ui.Gradient.linear(
          Offset(tailX, tailY),
          Offset(headX, headY),
          <Color>[
            const Color(0xFFE8F1FF).withValues(alpha: 0.0),
            const Color(0xFFE8F1FF).withValues(alpha: streak.opacity),
          ],
        )
        ..strokeWidth = streak.width
        ..strokeCap = StrokeCap.round;
      canvas.drawLine(Offset(tailX, tailY), Offset(headX, headY), paint);
    }
  }

  @override
  bool shouldRepaint(covariant RainPainter oldDelegate) =>
      oldDelegate.time != time;
}

/// One rain streak: a fixed start column, a phase in the loop,
/// and a fall speed. All values are deterministic per index.
class _RainStreak {
  const _RainStreak({
    required this.x,
    required this.phase,
    required this.speed,
    required this.length,
    required this.width,
    required this.opacity,
  });

  /// Horizontal start, 0..1 of the screen width.
  final double x;

  /// Start offset in the cycle, 0..1.
  final double phase;

  /// Cycles per 60 s clock.
  final double speed;

  /// Streak length in pixels.
  final double length;

  /// Stroke width in pixels.
  final double width;

  /// Head opacity, 0..1.
  final double opacity;
}

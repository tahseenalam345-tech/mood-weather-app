import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

/// Animated falling rain (v4.3, reworked v4.10) — the Udaas rain
/// field.
///
/// The v4.2 rain sprites (10x68 px PNGs) were too faint and small
/// to see on the misty-blue sky, so the rain is now drawn. The user
/// explicitly authorised CustomPainter for this rain (the one drawn
/// element in the app — everything else stays 3D PNGs, gradients
/// and shaders).
///
/// v4.10 — the rain falls FROM INSIDE the clouds, not over them:
/// the [AmbientLayer] positions this canvas strictly below the
/// lower cloud boundary (y >= screenHeight * 0.22) and wraps it in
/// a [ClipRect], so no streak ever paints above the clouds. The
/// field itself has two depths — fast crisp foreground drops and
/// slower blurred background mist rain — with a subtle wind sway,
/// plus faint water splash ripples near the bottom glass card.
///
/// Each streak is deterministic (seeded per index), so the field
/// never jumps on a rebuild: [time] is the ambient layer's 60 s
/// clock (0..1), a foreground streak crosses the screen in
/// ~0.9–1.3 s, and the whole field is angled ~9° off vertical,
/// drifting with the wind. Streaks are drawn with a linear-gradient
/// shader — a bright head fading to a transparent tail — so they
/// read as real rain, not hard lines.
class RainCanvas extends StatelessWidget {
  const RainCanvas({super.key, required this.time});

  /// Ambient clock, 0..1 per 60 s loop.
  final double time;

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: <Widget>[
        // Background mist rain — slower, thinner, fainter, softly
        // blurred, so it reads as distant rain behind the main
        // field. The blur is inside the stack, so the parent's
        // ClipRect still cuts everything at the cloud boundary.
        Positioned.fill(
          child: ImageFiltered(
            imageFilter: ui.ImageFilter.blur(sigmaX: 1.2, sigmaY: 1.2),
            child: CustomPaint(
              painter: RainPainter(time: time, background: true),
            ),
          ),
        ),
        // Foreground rain — fast, crisp, bright drops.
        Positioned.fill(
          child: CustomPaint(
            painter: RainPainter(time: time, background: false),
          ),
        ),
        // Faint splash ripples near the bottom glass card.
        Positioned.fill(
          child: CustomPaint(painter: _RipplePainter(time: time)),
        ),
      ],
    );
  }
}

/// The rain field itself — unit-testable like [RipplePainter]:
/// paint it to a PictureRecorder at several times and it must
/// never throw.
class RainPainter extends CustomPainter {
  RainPainter({required this.time, this.background = false})
      : _streaks = background
            ? _buildBackgroundStreaks()
            : _buildForegroundStreaks();

  /// Ambient clock, 0..1 per 60 s loop.
  final double time;

  /// True for the slow blurred background mist rain, false for
  /// the fast crisp foreground drops.
  final bool background;

  /// How many streaks fill the screen.
  static const int foregroundStreakCount = 44;
  static const int backgroundStreakCount = 26;

  /// Diagonal drift: how far a streak moves sideways per pixel
  /// it falls (~9° off vertical).
  static const double driftX = 0.16;

  final List<_RainStreak> _streaks;

  static List<_RainStreak> _buildForegroundStreaks() {
    final math.Random rand = math.Random(20261206);
    return List<_RainStreak>.generate(foregroundStreakCount, (i) {
      return _RainStreak(
        x: rand.nextDouble(),
        phase: rand.nextDouble(),
        // Cycles per 60 s clock: a streak crosses the screen in
        // ~0.9–1.3 s.
        speed: 46 + rand.nextDouble() * 22,
        length: 64 + rand.nextDouble() * 56,
        width: 1.4 + rand.nextDouble() * 1.2,
        opacity: 0.35 + rand.nextDouble() * 0.4,
        swayAmp: 4 + rand.nextDouble() * 8,
      );
    });
  }

  static List<_RainStreak> _buildBackgroundStreaks() {
    final math.Random rand = math.Random(20261210);
    return List<_RainStreak>.generate(backgroundStreakCount, (i) {
      return _RainStreak(
        x: rand.nextDouble(),
        phase: rand.nextDouble(),
        // Slower: a streak crosses the screen in ~1.8–2.7 s.
        speed: 22 + rand.nextDouble() * 12,
        length: 40 + rand.nextDouble() * 40,
        width: 0.8 + rand.nextDouble() * 0.6,
        opacity: 0.12 + rand.nextDouble() * 0.16,
        swayAmp: 6 + rand.nextDouble() * 10,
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
      // Gentle wind sway: the whole streak drifts sideways as it
      // falls, on a slow ~40 s cycle, so the field breathes.
      final double sway = streak.swayAmp *
          math.sin((time * 1.5 + streak.phase) * math.pi * 2);
      final double headX = streak.x * w + headY * driftX + sway;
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
      oldDelegate.time != time || oldDelegate.background != background;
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
    required this.swayAmp,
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

  /// Horizontal wind-sway amplitude in pixels.
  final double swayAmp;
}

/// Faint water splash ripples near the bottom of the rain field
/// (v4.10) — expanding ellipses that fade as they grow, like
/// raindrops landing on a puddle below the glass card. Subtle by
/// design: a 0.22 peak alpha that fades to nothing.
class _RipplePainter extends CustomPainter {
  _RipplePainter({required this.time}) : _ripples = _buildRipples();

  /// Ambient clock, 0..1 per 60 s loop.
  final double time;

  final List<_Ripple> _ripples;

  static List<_Ripple> _buildRipples() {
    final math.Random rand = math.Random(20261210);
    return List<_Ripple>.generate(8, (_) {
      return _Ripple(
        x: rand.nextDouble(),
        // Ripples live in the lower band of the rain field, near
        // the bottom glass card.
        y: 0.80 + rand.nextDouble() * 0.14,
        phase: rand.nextDouble(),
        // Cycles per 60 s clock: one ripple every ~6–10 s.
        speed: 6 + rand.nextDouble() * 4,
      );
    });
  }

  @override
  void paint(Canvas canvas, Size size) {
    for (final _Ripple ripple in _ripples) {
      final double progress = (time * ripple.speed + ripple.phase) % 1.0;
      final double radiusX = 2.0 + progress * 14.0;
      final double alpha = (1.0 - progress) * 0.22;
      final Paint paint = Paint()
        ..color = const Color(0xFFE8F1FF).withValues(alpha: alpha)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2;
      canvas.drawOval(
        Rect.fromCenter(
          center: Offset(
            ripple.x * size.width,
            ripple.y * size.height,
          ),
          width: radiusX * 2,
          // A ripple seen at a slant: wide, shallow ellipse.
          height: radiusX * 2 * 0.28,
        ),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _RipplePainter oldDelegate) =>
      oldDelegate.time != time;
}

/// One splash ripple: a fixed spot in the lower rain field, a
/// phase in the loop, and an expansion speed.
class _Ripple {
  const _Ripple({
    required this.x,
    required this.y,
    required this.phase,
    required this.speed,
  });

  /// Horizontal position, 0..1 of the field width.
  final double x;

  /// Vertical position, 0..1 of the field height.
  final double y;

  /// Start offset in the cycle, 0..1.
  final double phase;

  /// Cycles per 60 s clock.
  final double speed;
}

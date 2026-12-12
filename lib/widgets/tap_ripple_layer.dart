import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../models/mood.dart';
import '../theme/mood_theme.dart';

/// One tap ripple: a short-lived burst drawn at [position] (0..1
/// fractions of the layer) in the style of [mood].
///
/// [birth] is the loop time in seconds (0..60) when the tap landed;
/// [Ripple.progress] wraps it across the 60 s loop boundary.
class Ripple {
  const Ripple({
    required this.position,
    required this.birth,
    required this.mood,
    required this.seed,
  });

  /// Ripple lifetime in seconds.
  static const double lifetime = 1.4;

  /// 0..1 progress of a ripple born at [birth] at loop time [seconds];
  /// >= 1.0 once it has faded out.
  static double progress(double birth, double seconds) {
    return ((seconds - birth) % 60.0) / lifetime;
  }

  final Offset position;
  final double birth;
  final Mood mood;
  final int seed;
}

double _hash(int n) {
  final double h = math.sin(n * 127.1 + 311.7) * 43758.5453;
  return h - h.floorToDouble();
}

/// Tap ripple layer (v4) — the only thing left of the old
/// WeatherCanvas.
///
/// v4 removed the whole drawn-weather particle field (sun glow,
/// rain streaks, storm clouds, embers, stars, fog banks, pollen
/// dots, shooting stars): the weather is now real 3D overlay PNGs
/// behind the glass, and the ambient layer adds the moon, fog and
/// petals where they complement it. What stays is the
/// Phase 4 interaction — a tap on the open sky spawns a ripple in
/// the current mood's style (light pulse, rain rings, ember burst,
/// star sparkle, fog puff, pollen drift). A ripple is an
/// interaction effect, not a weather element, so it is painted
/// with a small [CustomPainter] — nothing here draws sun, moon,
/// cloud, wind or petals.
///
/// The detector sits under the content: interactive widgets above
/// hit-test first and win their taps, while taps on the open sky
/// reach this detector and spawn a ripple.
class TapRippleLayer extends StatefulWidget {
  const TapRippleLayer({
    super.key,
    required this.mood,
    required this.theme,
  });

  final Mood mood;
  final MoodTheme theme;

  @override
  State<TapRippleLayer> createState() => _TapRippleLayerState();
}

class _TapRippleLayerState extends State<TapRippleLayer>
    with SingleTickerProviderStateMixin {
  /// 60 s loop clock that drives the ripple lifetimes.
  late final AnimationController _loop;

  /// Active tap ripples. Pruned once they fade out (~1.4 s each).
  List<Ripple> _ripples = <Ripple>[];

  @override
  void initState() {
    super.initState();
    // v1.15.1 — the 60 s loop does NOT run from birth: it only
    // animates while ripples are alive (started on tap, stopped
    // when the last ripple fades), so an idle sky costs zero
    // frames instead of a full-screen repaint every frame
    // forever, including during Log scroll. PauseOnScroll in
    // the atmosphere additionally freezes it mid-scroll.
    _loop = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 60),
    );
  }

  @override
  void dispose() {
    _loop.dispose();
    super.dispose();
  }

  /// A tap on the open sky spawns a ripple in the current mood's
  /// style. Taps on interactive content above (orbs, buttons,
  /// quote) win the gesture arena first, so they never spawn
  /// ripples.
  void _onTapDown(TapDownDetails details) {
    final RenderBox? box = context.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize) return;
    final Offset local = box.globalToLocal(details.globalPosition);
    final Offset fraction = Offset(
      (local.dx / box.size.width).clamp(0.0, 1.0),
      (local.dy / box.size.height).clamp(0.0, 1.0),
    );
    if (!_loop.isAnimating) _loop.repeat();
    setState(() {
      _ripples.add(Ripple(
        position: fraction,
        birth: _loop.value * 60.0,
        mood: widget.mood,
        seed: _ripples.length,
      ));
      // Cap the list so frantic tapping can't grow it unboundedly.
      if (_ripples.length > 32) {
        _ripples.removeRange(0, _ripples.length - 32);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onTapDown: _onTapDown,
      child: AnimatedBuilder(
        animation: _loop,
        builder: (context, child) {
          final double seconds = _loop.value * 60.0;
          final List<Ripple> alive = _ripples
              .where((Ripple r) => Ripple.progress(r.birth, seconds) < 1.0)
              .toList();
          if (alive.length != _ripples.length) {
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (mounted) {
                setState(() {
                  _ripples = alive;
                });
                // Last ripple faded: stop the ticker entirely
                // until the next tap (v1.15.1).
                if (alive.isEmpty) _loop.stop();
              }
            });
          }
          return CustomPaint(
            painter: RipplePainter(
              time: _loop.value,
              theme: widget.theme,
              ripples: alive,
            ),
          );
        },
      ),
    );
  }
}

/// Paints only the live tap ripples. [time] is the 60 s loop
/// progress 0..1; [theme] is the active [MoodTheme].
class RipplePainter extends CustomPainter {
  RipplePainter({
    required this.time,
    required this.theme,
    this.ripples = const <Ripple>[],
  });

  final double time;
  final MoodTheme theme;

  /// Live tap ripples, painted above the atmosphere.
  final List<Ripple> ripples;

  final Paint _fill = Paint();
  final Paint _stroke = Paint()
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round;

  @override
  void paint(Canvas canvas, Size size) {
    final double seconds = time * 60.0;
    for (final Ripple ripple in ripples) {
      final double p = Ripple.progress(ripple.birth, seconds);
      if (p < 0.0 || p >= 1.0) continue;
      final Offset center = Offset(
        ripple.position.dx * size.width,
        ripple.position.dy * size.height,
      );
      _paintRipple(canvas, size, center, ripple, p);
    }
  }

  @override
  bool shouldRepaint(covariant RipplePainter oldDelegate) {
    return oldDelegate.time != time ||
        oldDelegate.theme != theme ||
        oldDelegate.ripples != ripples;
  }

  void _paintRipple(
    Canvas canvas,
    Size size,
    Offset center,
    Ripple ripple,
    double p,
  ) {
    final double fade = 1.0 - p;
    final double maxR = math.min(size.width, size.height) * 0.22;
    switch (ripple.mood) {
      case Mood.khush:
        // Light pulse: expanding ring + soft glow.
        _fill.color = theme.orbGlow.withValues(alpha: 0.14 * fade);
        canvas.drawCircle(center, maxR * (0.25 + 0.55 * p), _fill);
        _stroke.color = theme.orbGlow.withValues(alpha: 0.6 * fade);
        _stroke.strokeWidth = 3;
        canvas.drawCircle(center, maxR * (0.2 + 0.8 * p), _stroke);
      case Mood.udaas:
        // Rain rings: three concentric ripples, staggered.
        _stroke.strokeWidth = 2;
        for (int i = 0; i < 3; i++) {
          final double local = (p - i * 0.18).clamp(0.0, 1.0);
          if (local <= 0.0) continue;
          _stroke.color =
              theme.orbGlow.withValues(alpha: 0.5 * (1.0 - local));
          canvas.drawCircle(center, maxR * (0.15 + 0.85 * local), _stroke);
        }
      case Mood.ghussa:
        // Ember burst: ten sparks flying out from the tap point.
        for (int i = 0; i < 10; i++) {
          final double angle =
              _hash(ripple.seed * 31 + i * 7) * math.pi * 2;
          final double distance = maxR * (0.1 + 0.9 * p);
          final Offset pos = center +
              Offset(math.cos(angle), math.sin(angle)) * distance;
          _fill.color = theme.orbGlow.withValues(alpha: 0.9 * fade);
          canvas.drawCircle(pos, 3.0 * (1.0 - p) + 1.0, _fill);
        }
      case Mood.thakaHua:
        // Star sparkle: a four-point star that grows and fades.
        final double len = maxR * (0.25 + 0.45 * p);
        _stroke.color = Colors.white.withValues(alpha: 0.9 * fade);
        _stroke.strokeWidth = 2;
        canvas.drawLine(
            center + Offset(-len, 0), center + Offset(len, 0), _stroke);
        canvas.drawLine(
            center + Offset(0, -len), center + Offset(0, len), _stroke);
        _fill.color = Colors.white.withValues(alpha: 0.9 * fade);
        canvas.drawCircle(center, 3.0, _fill);
        for (int i = 0; i < 6; i++) {
          final double angle =
              _hash(ripple.seed * 17 + i * 3) * math.pi * 2;
          final Offset pos = center +
              Offset(math.cos(angle), math.sin(angle)) * maxR * 0.45 * p;
          _fill.color = Colors.white.withValues(alpha: 0.6 * fade);
          canvas.drawCircle(pos, 1.6, _fill);
        }
      case Mood.pareshan:
        // Fog puff: soft expanding discs, like the fog banks.
        final double radius = maxR * (0.3 + 0.7 * p);
        _fill.color = theme.blobOne.withValues(alpha: 0.05 * fade);
        canvas.drawCircle(center, radius * 1.35, _fill);
        _fill.color = theme.blobOne.withValues(alpha: 0.09 * fade);
        canvas.drawCircle(center, radius, _fill);
        _fill.color = theme.blobOne.withValues(alpha: 0.12 * fade);
        canvas.drawCircle(center, radius * 0.7, _fill);
      case Mood.purSukoon:
        // Pollen drift: three soft glowing dots floating out and up.
        for (int i = 0; i < 3; i++) {
          final double angle =
              _hash(ripple.seed * 13 + i * 5) * math.pi * 2;
          final Offset pos = center +
              Offset(math.cos(angle), math.sin(angle)) *
                  maxR *
                  (0.2 + 0.8 * p) +
              Offset(0, -p * 24);
          final Color dotColor = i.isEven ? theme.orbGlow : theme.orbBase;
          _fill.color = dotColor.withValues(alpha: 0.7 * fade);
          canvas.drawCircle(pos, 5.0 * (1.0 - p * 0.5), _fill);
          _fill.color = Colors.white.withValues(alpha: 0.7 * fade);
          canvas.drawCircle(pos, 2.0, _fill);
        }
    }
  }
}

import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sensors_plus/sensors_plus.dart';

import '../models/mood.dart';
import '../theme/mood_theme.dart';

/// One tap ripple: a short-lived burst drawn at [position] (0..1
/// fractions of the canvas) in the style of [mood].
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

/// Full-screen animated weather layer, painted between the liquid
/// gradient blobs and the home content.
///
/// Two controllers: one repeats forever (60 s loop) and drives all
/// particle motion; a second 900 ms controller cross-fades the particle
/// systems when the mood changes, so the weather morphs instead of
/// snapping. Colours come from the lerped [MoodTheme], so particles
/// tint along with the gradient.
///
/// Phase 4: taps on the open sky spawn a ripple in the current mood's
/// style, and the device accelerometer drifts the particles slightly
/// (leaves, rain, embers, stars). Both degrade gracefully: no sensor
/// means zero tilt, and taps on interactive content above never spawn
/// ripples because that content wins the gesture arena first.
///
/// Performance: particle positions are precomputed once per mood from
/// fixed seeds and derived from the loop time — nothing is allocated
/// inside [WeatherPainter.paint] except one radial-gradient shader for
/// the sun, moon and fog glow.
class WeatherCanvas extends StatefulWidget {
  const WeatherCanvas({
    super.key,
    required this.mood,
    required this.theme,
  });

  final Mood mood;
  final MoodTheme theme;

  @override
  State<WeatherCanvas> createState() => _WeatherCanvasState();
}

class _WeatherCanvasState extends State<WeatherCanvas>
    with TickerProviderStateMixin {
  late final AnimationController _loop;
  late final AnimationController _morph;
  late Mood _fromMood;
  late Mood _toMood;
  late MoodTheme _fromTheme;
  late MoodTheme _toTheme;

  /// Active tap ripples. Pruned once they fade out (~1.4 s each).
  List<Ripple> _ripples = <Ripple>[];

  /// Latest device tilt, -1..1 on each axis (0 = upright). Stays zero
  /// when the device has no accelerometer (web/desktop), so particles
  /// behave exactly as before.
  Offset _tilt = Offset.zero;
  StreamSubscription<AccelerometerEvent>? _tiltSub;

  @override
  void initState() {
    super.initState();
    _loop = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 60),
    )..repeat();
    _morph = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    )..value = 1.0;
    _fromMood = widget.mood;
    _toMood = widget.mood;
    _fromTheme = widget.theme;
    _toTheme = widget.theme;
    _startTilt();
  }

  /// Subscribes to the accelerometer for the tilt drift. Any failure —
  /// no sensor, missing plugin, stream error — leaves [_tilt] at zero
  /// and the particles behave as before.
  ///
  /// Phones only: on web/desktop the sensors method channel has no
  /// implementation, and its fire-and-forget sampling-period call
  /// would surface as an unhandled MissingPluginException that no
  /// try/catch or stream onError can reach. Those platforms simply
  /// get no tilt, which is the graceful fallback.
  void _startTilt() {
    if (defaultTargetPlatform != TargetPlatform.android &&
        defaultTargetPlatform != TargetPlatform.iOS) {
      return;
    }
    try {
      _tiltSub = accelerometerEventStream().listen(
        (AccelerometerEvent event) {
          // No setState: the 60 s loop controller rebuilds every frame
          // anyway, so the new tilt is picked up on the next frame.
          // x: tilting right drifts particles right; z: tilting the
          // top away drifts them down the screen.
          _tilt = Offset(
            (event.x / 9.81).clamp(-1.0, 1.0),
            (event.z / 9.81).clamp(-1.0, 1.0),
          );
        },
        onError: (_) {
          _tiltSub = null;
        },
        cancelOnError: true,
      );
    } catch (_) {
      _tiltSub = null;
    }
  }

  /// A tap on the open sky spawns a ripple in the current mood's
  /// style. Taps on interactive content above (orbs, buttons, quote)
  /// win the gesture arena first, so they never spawn ripples.
  void _onTapDown(TapDownDetails details) {
    final RenderBox? box = context.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize) return;
    final Offset local = box.globalToLocal(details.globalPosition);
    final Offset fraction = Offset(
      (local.dx / box.size.width).clamp(0.0, 1.0),
      (local.dy / box.size.height).clamp(0.0, 1.0),
    );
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
  void didUpdateWidget(covariant WeatherCanvas oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.mood != _toMood) {
      // Capture the currently displayed (possibly mid-morph) theme so
      // colours never jump when moods are tapped in quick succession.
      final double eased = Curves.easeInOut.transform(_morph.value);
      _fromTheme = MoodTheme.lerp(_fromTheme, _toTheme, eased);
      _fromMood = _toMood;
      _toMood = widget.mood;
      _toTheme = widget.theme;
      _morph.forward(from: 0.0);
    }
  }

  @override
  void dispose() {
    _tiltSub?.cancel();
    _loop.dispose();
    _morph.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // The detector sits under the content: interactive widgets above
    // hit-test first and win their taps, while taps on the open sky
    // reach this detector and spawn a ripple.
    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onTapDown: _onTapDown,
      child: AnimatedBuilder(
        animation: Listenable.merge([_loop, _morph]),
        builder: (context, child) {
          final double eased = Curves.easeInOut.transform(_morph.value);
          final MoodTheme theme = MoodTheme.lerp(_fromTheme, _toTheme, eased);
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
              }
            });
          }
          return CustomPaint(
            painter: WeatherPainter(
              fromMood: _fromMood,
              toMood: _toMood,
              morph: eased,
              time: _loop.value,
              theme: theme,
              ripples: alive,
              tilt: _tilt,
            ),
          );
        },
      ),
    );
  }
}

/// One particle of a weather system. The meaning of [size] and [speed]
/// depends on the system that owns it (streak length, radius, fall
/// speed, …); [x] and [y] are 0..1 fractions of the canvas.
class _Particle {
  const _Particle(this.x, this.y, this.size, this.speed, this.phase);

  final double x;
  final double y;
  final double size;
  final double speed;
  final double phase;
}

List<_Particle> _field(
  int seed,
  int count,
  double sizeMin,
  double sizeMax,
  double speedMin,
  double speedMax,
) {
  final math.Random random = math.Random(seed);
  return List<_Particle>.generate(
    count,
    (_) => _Particle(
      random.nextDouble(),
      random.nextDouble(),
      sizeMin + random.nextDouble() * (sizeMax - sizeMin),
      speedMin + random.nextDouble() * (speedMax - speedMin),
      random.nextDouble() * math.pi * 2,
    ),
  );
}

// Rain streaks: size = streak length (fraction of height),
// speed = screen-heights fallen per second.
final List<_Particle> _rain = _field(11, 70, 0.02, 0.05, 0.9, 1.6);
// Stars: size = radius in px, speed = twinkle frequency.
final List<_Particle> _stars = _field(23, 70, 0.8, 2.4, 0.4, 1.8);
// Embers: size = radius in px, speed = screens risen per second.
final List<_Particle> _embers = _field(37, 30, 1.5, 3.5, 0.04, 0.12);
// Leaves: size = leaf size in px, speed = screens fallen per second.
final List<_Particle> _leaves = _field(41, 22, 11, 20, 0.03, 0.07);
// Wind streaks: size = length (fraction of width),
// speed = screens crossed per second.
final List<_Particle> _wind = _field(53, 22, 0.08, 0.2, 0.25, 0.6);
// Fog banks: size = width (fraction of width), speed = drift rate.
final List<_Particle> _fog = _field(67, 6, 0.5, 0.9, 0.015, 0.04);
// Sparkles: size = radius in px, speed = twinkle frequency.
final List<_Particle> _sparkles = _field(71, 16, 1.5, 3.5, 0.6, 2.2);

/// Unit leaf centred on the origin, pointing up; scaled at draw time.
final Path _leafPath = Path()
  ..moveTo(0, -0.5)
  ..quadraticBezierTo(0.45, -0.15, 0, 0.5)
  ..quadraticBezierTo(-0.45, -0.15, 0, -0.5)
  ..close();

double _wrap01(double value) => value - value.floorToDouble();

double _hash(int n) {
  final double h = math.sin(n * 127.1 + 311.7) * 43758.5453;
  return h - h.floorToDouble();
}

double _gauss(double x, double center, double width) {
  final double d = (x - center) / width;
  return math.exp(-d * d);
}

/// Soft, infrequent lightning flash, 0..1. Deterministic so it never
/// strobes: at most one short double-blink per 7 s window, and only in
/// about half of the windows.
double _flashEnvelope(double seconds) {
  const double period = 7.0;
  final int slot = (seconds / period).floor();
  final double h = _hash(slot);
  if (h < 0.5) return 0.0;
  final double start = 1.0 + h * 3.5;
  final double local = seconds % period - start;
  if (local < 0.0 || local > 0.5) return 0.0;
  return math.max(
    _gauss(local, 0.06, 0.05),
    _gauss(local, 0.28, 0.07),
  );
}

/// Shooting-star progress 0..1 while one is crossing, else -1.
double _shootingProgress(double seconds) {
  const double period = 9.0;
  final int slot = (seconds / period).floor();
  final double h = _hash(slot + 500);
  if (h < 0.35) return -1.0;
  final double start = 1.0 + h * 5.0;
  final double local = seconds % period - start;
  if (local < 0.0 || local > 0.9) return -1.0;
  return local / 0.9;
}

/// Paints one mood's particle weather. [morph] cross-fades between
/// [fromMood] and [toMood] (1.0 = fully [toMood]); [time] is the 60 s
/// loop progress 0..1; [theme] is the already-lerped [MoodTheme].
class WeatherPainter extends CustomPainter {
  WeatherPainter({
    required this.fromMood,
    required this.toMood,
    required this.morph,
    required this.time,
    required this.theme,
    this.ripples = const <Ripple>[],
    this.tilt = Offset.zero,
  });

  final Mood fromMood;
  final Mood toMood;
  final double morph;
  final double time;
  final MoodTheme theme;

  /// Live tap ripples, painted above the weather.
  final List<Ripple> ripples;

  /// Device tilt, -1..1 on each axis (0 = upright). Drifts particles
  /// slightly; zero on devices without an accelerometer.
  final Offset tilt;

  final Paint _fill = Paint();
  final Paint _stroke = Paint()
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round;

  @override
  void paint(Canvas canvas, Size size) {
    final double seconds = time * 60.0;
    if (morph >= 1.0) {
      _paintMood(canvas, size, toMood, seconds, 1.0);
    } else if (morph <= 0.0) {
      _paintMood(canvas, size, fromMood, seconds, 1.0);
    } else {
      _paintMood(canvas, size, fromMood, seconds, 1.0 - morph);
      _paintMood(canvas, size, toMood, seconds, morph);
    }
    _paintRipples(canvas, size, seconds);
  }

  @override
  bool shouldRepaint(covariant WeatherPainter oldDelegate) {
    return oldDelegate.fromMood != fromMood ||
        oldDelegate.toMood != toMood ||
        oldDelegate.morph != morph ||
        oldDelegate.time != time ||
        oldDelegate.theme != theme ||
        oldDelegate.ripples != ripples ||
        oldDelegate.tilt != tilt;
  }

  /// Tilt drift as a fraction of the canvas, scaled per particle type.
  /// Kept small on purpose — a gentle stir, not a storm.
  double _tiltX(double factor) => tilt.dx * factor;
  double _tiltY(double factor) => tilt.dy * factor;

  /// Tap ripples, painted above the weather. Each ripple fades out
  /// over [Ripple.lifetime] seconds; expired ones are pruned by the
  /// state, so this only ever sees live ripples.
  void _paintRipples(Canvas canvas, Size size, double seconds) {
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
        // Leaf flutter: three small leaves drifting out and up.
        for (int i = 0; i < 3; i++) {
          final double angle =
              _hash(ripple.seed * 13 + i * 5) * math.pi * 2;
          final Offset pos = center +
              Offset(math.cos(angle), math.sin(angle)) *
                  maxR *
                  (0.2 + 0.8 * p) +
              Offset(0, -p * 24);
          final Color leafColor = i.isEven ? theme.orbGlow : theme.orbBase;
          canvas.save();
          canvas.translate(pos.dx, pos.dy);
          canvas.rotate(p * 2.0 + i * 1.1);
          canvas.scale(14.0, 14.0);
          _fill.color = leafColor.withValues(alpha: 0.8 * fade);
          canvas.drawPath(_leafPath, _fill);
          canvas.restore();
        }
    }
  }

  void _paintMood(
    Canvas canvas,
    Size size,
    Mood mood,
    double seconds,
    double alpha,
  ) {
    if (alpha <= 0.01) return;
    switch (mood) {
      case Mood.khush:
        _paintKhush(canvas, size, seconds, alpha);
      case Mood.udaas:
        _paintUdaas(canvas, size, seconds, alpha);
      case Mood.ghussa:
        _paintGhussa(canvas, size, seconds, alpha);
      case Mood.thakaHua:
        _paintThakaHua(canvas, size, seconds, alpha);
      case Mood.pareshan:
        _paintPareshan(canvas, size, seconds, alpha);
      case Mood.purSukoon:
        _paintPurSukoon(canvas, size, seconds, alpha);
    }
  }

  /// Three concentric discs fake a soft glow without a blur filter.
  void _glow(Canvas canvas, Offset center, double radius, Color color,
      double alpha) {
    _fill.color = color.withValues(alpha: alpha * 0.30);
    canvas.drawCircle(center, radius, _fill);
    _fill.color = color.withValues(alpha: alpha * 0.12);
    canvas.drawCircle(center, radius * 1.7, _fill);
    _fill.color = color.withValues(alpha: alpha * 0.05);
    canvas.drawCircle(center, radius * 2.5, _fill);
  }

  /// Khush — glowing liquid sun with slowly rotating rays, a soft
  /// rainbow arc, and twinkling sparkles.
  void _paintKhush(Canvas canvas, Size size, double seconds, double alpha) {
    final double w = size.width;
    final double h = size.height;
    final double r = math.min(w, h) * 0.16;
    final Offset center = Offset(
      w * (0.72 + _tiltX(0.008)),
      h * (0.15 + _tiltY(0.008)),
    );

    _glow(canvas, center, r, theme.orbGlow, alpha);

    // Core disc: white centre fading to the mood's orb colours.
    _fill.shader = ui.Gradient.radial(
      center,
      r,
      <Color>[Colors.white, theme.orbGlow, theme.orbBase],
      const <double>[0.0, 0.55, 1.0],
    );
    canvas.drawCircle(center, r, _fill);
    _fill.shader = null;

    // Twelve rays, rotating very slowly.
    _stroke.color = theme.orbGlow.withValues(alpha: 0.55 * alpha);
    _stroke.strokeWidth = 3;
    final double baseAngle = seconds * 0.05;
    for (int i = 0; i < 12; i++) {
      final double angle = baseAngle + i * math.pi / 6;
      final Offset direction = Offset(math.cos(angle), math.sin(angle));
      canvas.drawLine(
        center + direction * r * 1.3,
        center + direction * r * 1.62,
        _stroke,
      );
    }

    // Soft rainbow arc, lower left.
    final Offset arcCenter = Offset(w * 0.12, h * 0.88);
    const List<Color> bands = <Color>[
      Color(0xFFFF6B6B),
      Color(0xFFFFA94D),
      Color(0xFFFFD43B),
      Color(0xFF69DB7C),
    ];
    _stroke.strokeWidth = 6;
    for (int i = 0; i < bands.length; i++) {
      _stroke.color = bands[i].withValues(alpha: 0.22 * alpha);
      canvas.drawArc(
        Rect.fromCircle(center: arcCenter, radius: w * 0.30 + i * 9),
        math.pi,
        math.pi,
        false,
        _stroke,
      );
    }

    // Twinkling sparkles, drifting a touch with the tilt.
    for (final _Particle p in _sparkles) {
      final double twinkle =
          0.25 + 0.75 * math.sin(seconds * p.speed + p.phase).abs();
      _fill.color = Colors.white.withValues(alpha: 0.7 * twinkle * alpha);
      canvas.drawCircle(
        Offset(
          (p.x + _tiltX(0.01)) * w,
          (p.y + _tiltY(0.01)) * h,
        ),
        p.size,
        _fill,
      );
    }
  }

  /// Udaas — falling rain streaks, a soft cloud wash, and an occasional
  /// gentle lightning flash (never strobing).
  void _paintUdaas(Canvas canvas, Size size, double seconds, double alpha) {
    final double w = size.width;
    final double h = size.height;

    // Soft rain-cloud wash across the top.
    _fill.color = theme.blobTwo.withValues(alpha: 0.10 * alpha);
    canvas.drawOval(
      Rect.fromCenter(
        center: Offset(w * 0.3, h * 0.06),
        width: w * 0.9,
        height: h * 0.16,
      ),
      _fill,
    );
    _fill.color = theme.blobTwo.withValues(alpha: 0.08 * alpha);
    canvas.drawOval(
      Rect.fromCenter(
        center: Offset(w * 0.75, h * 0.10),
        width: w * 0.7,
        height: h * 0.13,
      ),
      _fill,
    );

    // Rain streaks, slightly slanted — the tilt leans them further.
    _stroke.color = theme.orbGlow.withValues(alpha: 0.38 * alpha);
    _stroke.strokeWidth = 1.5;
    for (final _Particle p in _rain) {
      final double x = (_wrap01(p.x + seconds * 0.01) + _tiltX(0.02)) * w;
      final double y = _wrap01(p.y + seconds * p.speed) * h;
      final double len = p.size * h;
      canvas.drawLine(
        Offset(x, y),
        Offset(x - w * 0.012 + tilt.dx * w * 0.012, y + len),
        _stroke,
      );
    }

    // Occasional soft lightning.
    final double flash = _flashEnvelope(seconds);
    if (flash > 0.01) {
      final int slot = (seconds / 7.0).floor();
      final double topX = w * (0.45 + 0.2 * _hash(slot + 7));
      final Path bolt = Path()..moveTo(topX, 0);
      double bx = topX;
      double by = 0;
      for (int i = 0; i < 6; i++) {
        bx += (i.isEven ? 1 : -1) * w * 0.03 * (0.5 + _hash(slot * 13 + i));
        by += h * 0.055;
        bolt.lineTo(bx, by);
      }
      _stroke.color = Colors.white.withValues(alpha: 0.16 * flash * alpha);
      _stroke.strokeWidth = 10;
      canvas.drawPath(bolt, _stroke);
      _stroke.color = Colors.white.withValues(alpha: 0.75 * flash * alpha);
      _stroke.strokeWidth = 2.5;
      canvas.drawPath(bolt, _stroke);
      // Whole-sky soft flash, kept very subtle.
      _fill.color = Colors.white.withValues(alpha: 0.045 * flash * alpha);
      canvas.drawRect(Offset.zero & size, _fill);
    }
  }

  /// Ghussa — slow storm clouds, fast wind streaks, rising embers.
  void _paintGhussa(Canvas canvas, Size size, double seconds, double alpha) {
    final double w = size.width;
    final double h = size.height;

    // Slow storm clouds across the top third, nudged by the tilt.
    for (int i = 0; i < 4; i++) {
      final double drift = math.sin(seconds * 0.04 + i * 1.7) * w * 0.05;
      final Offset center = Offset(
        w * (0.15 + 0.24 * i) + drift + _tiltX(0.02) * w,
        h * (0.05 + 0.05 * (i % 2)),
      );
      _fill.color = theme.blobTwo.withValues(alpha: 0.30 * alpha);
      canvas.drawOval(
        Rect.fromCenter(center: center, width: w * 0.42, height: h * 0.09),
        _fill,
      );
    }

    // Fast wind streaks.
    _stroke.strokeWidth = 2;
    for (final _Particle p in _wind) {
      final double y = p.y * h;
      final double x = _wrap01(p.x + seconds * p.speed) * w * 1.2 - w * 0.1;
      final double len = p.size * w;
      _stroke.color =
          Colors.white.withValues(alpha: (0.18 + 0.25 * p.size) * alpha);
      canvas.drawLine(Offset(x, y), Offset(x + len, y + 4), _stroke);
    }

    // Rising embers, flickering, drifting with the tilt.
    for (final _Particle p in _embers) {
      final double y =
          (1.0 - _wrap01(p.y + seconds * p.speed)) * h + _tiltY(0.01) * h;
      final double x = (p.x + math.sin(seconds * 0.9 + p.phase) * 0.02 +
              _tiltX(0.03)) *
          w;
      final double flicker =
          0.35 + 0.65 * math.sin(seconds * 3.0 + p.phase).abs();
      _fill.color = theme.orbGlow.withValues(alpha: 0.85 * flicker * alpha);
      canvas.drawCircle(Offset(x, y), p.size, _fill);
    }
  }

  /// Thaka Hua — glowing crescent moon, twinkling stars, and an
  /// occasional shooting star.
  void _paintThakaHua(Canvas canvas, Size size, double seconds, double alpha) {
    final double w = size.width;
    final double h = size.height;
    final double r = math.min(w, h) * 0.11;
    final Offset center = Offset(
      w * (0.72 + _tiltX(0.008)),
      h * (0.15 + _tiltY(0.008)),
    );

    _glow(canvas, center, r, theme.orbGlow, alpha);

    // Crescent moon: outer disc minus an offset disc.
    final Path crescent = Path()
      ..addOval(Rect.fromCircle(center: center, radius: r))
      ..addOval(
        Rect.fromCircle(
          center: center + Offset(r * 0.5, -r * 0.28),
          radius: r * 0.92,
        ),
      )
      ..fillType = ui.PathFillType.evenOdd;
    _fill.shader = ui.Gradient.radial(
      center,
      r,
      <Color>[Colors.white, theme.orbGlow],
      const <double>[0.0, 1.0],
    );
    canvas.drawPath(crescent, _fill);
    _fill.shader = null;

    // Twinkling stars, with a whisper of tilt parallax.
    for (final _Particle p in _stars) {
      final double twinkle =
          0.25 + 0.75 * math.sin(seconds * p.speed + p.phase).abs();
      _fill.color = Colors.white.withValues(alpha: 0.85 * twinkle * alpha);
      canvas.drawCircle(
        Offset(
          (p.x + _tiltX(0.01)) * w,
          (p.y + _tiltY(0.01)) * h,
        ),
        p.size,
        _fill,
      );
    }

    // Shooting star.
    final double progress = _shootingProgress(seconds);
    if (progress >= 0.0) {
      final Offset head = Offset(
        w * (0.85 - progress * 0.55),
        h * (0.10 + progress * 0.30),
      );
      const Offset direction = Offset(-0.88, 0.47);
      _stroke.strokeWidth = 2;
      for (int i = 0; i < 5; i++) {
        final double a = (1.0 - i / 5) * 0.7 * (1.0 - progress) * alpha;
        _stroke.color = Colors.white.withValues(alpha: a);
        canvas.drawLine(
          head - direction * (i * 14.0),
          head - direction * ((i + 1) * 14.0),
          _stroke,
        );
      }
      _fill.color = Colors.white.withValues(alpha: 0.9 * alpha);
      canvas.drawCircle(head, 2.2, _fill);
    }
  }

  /// Pareshan — slow drifting fog banks over a dim soft light.
  void _paintPareshan(Canvas canvas, Size size, double seconds, double alpha) {
    final double w = size.width;
    final double h = size.height;

    // Dim soft light in the middle.
    _fill.shader = ui.Gradient.radial(
      Offset(w * 0.5, h * 0.35),
      w * 0.45,
      <Color>[
        theme.orbGlow.withValues(alpha: 0.14 * alpha),
        theme.orbGlow.withValues(alpha: 0.0),
      ],
      const <double>[0.0, 1.0],
    );
    canvas.drawRect(Offset.zero & size, _fill);
    _fill.shader = null;

    // Fog banks, layered in three discs for a soft edge, drifting
    // with the tilt.
    for (final _Particle p in _fog) {
      final double drift = math.sin(seconds * p.speed * 2 + p.phase) * w * 0.10;
      final Offset center =
          Offset(p.x * w + drift + _tiltX(0.03) * w, p.y * h);
      final double fw = p.size * w;
      final double fh = h * 0.10;
      _fill.color = theme.blobOne.withValues(alpha: 0.05 * alpha);
      canvas.drawOval(
        Rect.fromCenter(center: center, width: fw * 1.35, height: fh * 1.8),
        _fill,
      );
      _fill.color = theme.blobOne.withValues(alpha: 0.09 * alpha);
      canvas.drawOval(
        Rect.fromCenter(center: center, width: fw, height: fh * 1.3),
        _fill,
      );
      _fill.color = theme.blobOne.withValues(alpha: 0.12 * alpha);
      canvas.drawOval(
        Rect.fromCenter(center: center, width: fw * 0.7, height: fh),
        _fill,
      );
    }

    // A few slow dust motes.
    for (int i = 0; i < 6; i++) {
      final _Particle p = _sparkles[i];
      final double x = _wrap01(p.x + seconds * 0.005) * w;
      final double y = p.y * h + math.sin(seconds * 0.3 + p.phase) * 8;
      _fill.color = Colors.white.withValues(alpha: 0.20 * alpha);
      canvas.drawCircle(Offset(x, y), 1.6, _fill);
    }
  }

  /// Pur-Sukoon — leaves drifting down and swaying, with tiny pollen.
  void _paintPurSukoon(Canvas canvas, Size size, double seconds, double alpha) {
    final double w = size.width;
    final double h = size.height;

    // Gentle glow, upper left.
    _glow(
      canvas,
      Offset(w * 0.25, h * 0.12),
      math.min(w, h) * 0.12,
      theme.orbGlow,
      alpha * 0.7,
    );

    // Leaves drifting down, swaying side to side — the tilt pushes
    // them across the screen.
    for (int i = 0; i < _leaves.length; i++) {
      final _Particle p = _leaves[i];
      final double y =
          _wrap01(p.y + seconds * p.speed) * h * 1.05 - h * 0.02 + _tiltY(0.02) * h;
      final double x =
          (p.x + math.sin(seconds * 0.6 + p.phase) * 0.03 + _tiltX(0.06)) * w;
      final double angle = math.sin(seconds * 0.7 + p.phase) * 0.6;
      final Color leafColor = i.isEven ? theme.orbGlow : theme.orbBase;
      canvas.save();
      canvas.translate(x, y);
      canvas.rotate(angle);
      canvas.scale(p.size, p.size);
      _fill.color = leafColor.withValues(alpha: 0.75 * alpha);
      canvas.drawPath(_leafPath, _fill);
      canvas.restore();
    }

    // Tiny pollen dots, drifting with the tilt.
    for (int i = 0; i < 8; i++) {
      final _Particle p = _sparkles[i];
      final double x = (_wrap01(p.x + seconds * 0.008) + _tiltX(0.02)) * w;
      final double y = _wrap01(p.y + seconds * 0.01) * h;
      _fill.color = Colors.white.withValues(alpha: 0.35 * alpha);
      canvas.drawCircle(Offset(x, y), 1.5, _fill);
    }
  }
}

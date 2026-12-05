import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import '../models/mood.dart';
import '../theme/mood_theme.dart';

/// Full-screen animated weather layer, painted between the liquid
/// gradient blobs and the home content.
///
/// Two controllers: one repeats forever (60 s loop) and drives all
/// particle motion; a second 900 ms controller cross-fades the particle
/// systems when the mood changes, so the weather morphs instead of
/// snapping. Colours come from the lerped [MoodTheme], so particles
/// tint along with the gradient.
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
    _loop.dispose();
    _morph.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: Listenable.merge([_loop, _morph]),
      builder: (context, child) {
        final double eased = Curves.easeInOut.transform(_morph.value);
        final MoodTheme theme = MoodTheme.lerp(_fromTheme, _toTheme, eased);
        return CustomPaint(
          painter: WeatherPainter(
            fromMood: _fromMood,
            toMood: _toMood,
            morph: eased,
            time: _loop.value,
            theme: theme,
          ),
        );
      },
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
  });

  final Mood fromMood;
  final Mood toMood;
  final double morph;
  final double time;
  final MoodTheme theme;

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
  }

  @override
  bool shouldRepaint(covariant WeatherPainter oldDelegate) {
    return oldDelegate.fromMood != fromMood ||
        oldDelegate.toMood != toMood ||
        oldDelegate.morph != morph ||
        oldDelegate.time != time ||
        oldDelegate.theme != theme;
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
    final Offset center = Offset(w * 0.72, h * 0.15);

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

    // Twinkling sparkles.
    for (final _Particle p in _sparkles) {
      final double twinkle =
          0.25 + 0.75 * math.sin(seconds * p.speed + p.phase).abs();
      _fill.color = Colors.white.withValues(alpha: 0.7 * twinkle * alpha);
      canvas.drawCircle(Offset(p.x * w, p.y * h), p.size, _fill);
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

    // Rain streaks, slightly slanted.
    _stroke.color = theme.orbGlow.withValues(alpha: 0.38 * alpha);
    _stroke.strokeWidth = 1.5;
    for (final _Particle p in _rain) {
      final double x = _wrap01(p.x + seconds * 0.01) * w;
      final double y = _wrap01(p.y + seconds * p.speed) * h;
      final double len = p.size * h;
      canvas.drawLine(
        Offset(x, y),
        Offset(x - w * 0.012, y + len),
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

    // Slow storm clouds across the top third.
    for (int i = 0; i < 4; i++) {
      final double drift = math.sin(seconds * 0.04 + i * 1.7) * w * 0.05;
      final Offset center = Offset(
        w * (0.15 + 0.24 * i) + drift,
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

    // Rising embers, flickering.
    for (final _Particle p in _embers) {
      final double y = (1.0 - _wrap01(p.y + seconds * p.speed)) * h;
      final double x =
          (p.x + math.sin(seconds * 0.9 + p.phase) * 0.02) * w;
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
    final Offset center = Offset(w * 0.72, h * 0.15);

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

    // Twinkling stars.
    for (final _Particle p in _stars) {
      final double twinkle =
          0.25 + 0.75 * math.sin(seconds * p.speed + p.phase).abs();
      _fill.color = Colors.white.withValues(alpha: 0.85 * twinkle * alpha);
      canvas.drawCircle(Offset(p.x * w, p.y * h), p.size, _fill);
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

    // Fog banks, layered in three discs for a soft edge.
    for (final _Particle p in _fog) {
      final double drift = math.sin(seconds * p.speed * 2 + p.phase) * w * 0.10;
      final Offset center = Offset(p.x * w + drift, p.y * h);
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

    // Leaves drifting down, swaying side to side.
    for (int i = 0; i < _leaves.length; i++) {
      final _Particle p = _leaves[i];
      final double y = _wrap01(p.y + seconds * p.speed) * h * 1.05 - h * 0.02;
      final double x =
          (p.x + math.sin(seconds * 0.6 + p.phase) * 0.03) * w;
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

    // Tiny pollen dots.
    for (int i = 0; i < 8; i++) {
      final _Particle p = _sparkles[i];
      final double x = _wrap01(p.x + seconds * 0.008) * w;
      final double y = _wrap01(p.y + seconds * 0.01) * h;
      _fill.color = Colors.white.withValues(alpha: 0.35 * alpha);
      canvas.drawCircle(Offset(x, y), 1.5, _fill);
    }
  }
}

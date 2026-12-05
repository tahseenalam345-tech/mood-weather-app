import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../models/mood.dart';
import '../theme/mood_theme.dart';

/// Hero weather art that lives around the glossy hero orb.
///
/// The orb itself (Phase 1) stays; this paints mood art in the ring
/// around it — sun rays, rain, lightning, stars, fog wisps, leaves —
/// and cross-fades (~900 ms) when the mood changes. The art animates
/// on its own 6 s loop controller.
class HeroWeather extends StatelessWidget {
  const HeroWeather({super.key, required this.mood, required this.theme});

  final Mood mood;
  final MoodTheme theme;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 240,
      height: 240,
      child: Stack(
        alignment: Alignment.center,
        children: [
          AnimatedSwitcher(
            duration: const Duration(milliseconds: 900),
            transitionBuilder: (child, animation) =>
                FadeTransition(opacity: animation, child: child),
            child: _HeroArt(
              key: ValueKey<Mood>(mood),
              mood: mood,
              theme: theme,
            ),
          ),
          _HeroOrb(mood: mood, theme: theme),
        ],
      ),
    );
  }
}

class _HeroArt extends StatefulWidget {
  const _HeroArt({super.key, required this.mood, required this.theme});

  final Mood mood;
  final MoodTheme theme;

  @override
  State<_HeroArt> createState() => _HeroArtState();
}

class _HeroArtState extends State<_HeroArt>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 6),
    )..repeat();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, child) => CustomPaint(
        size: const Size(240, 240),
        painter: HeroWeatherPainter(
          mood: widget.mood,
          time: _controller.value,
          theme: widget.theme,
        ),
      ),
    );
  }
}

/// Large glossy orb at the centre of the hero art, showing the current
/// mood. Moved here from the home screen in Phase 2.
class _HeroOrb extends StatelessWidget {
  const _HeroOrb({required this.mood, required this.theme});

  final Mood mood;
  final MoodTheme theme;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 900),
        curve: Curves.easeInOut,
        width: 170,
        height: 170,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: RadialGradient(
            center: const Alignment(-0.3, -0.35),
            radius: 0.95,
            colors: [
              Colors.white.withValues(alpha: 0.75),
              theme.orbGlow.withValues(alpha: 0.65),
              theme.orbBase.withValues(alpha: 0.25),
            ],
            stops: const [0.0, 0.45, 1.0],
          ),
          boxShadow: [
            BoxShadow(
              color: theme.orbGlow.withValues(alpha: 0.45),
              blurRadius: 40,
              spreadRadius: 4,
            ),
          ],
        ),
        child: Center(
          child: Icon(mood.icon, color: Colors.white, size: 64),
        ),
      ),
    );
  }
}

/// Unit leaf centred on the origin, pointing up; scaled at draw time.
final Path _heroLeafPath = Path()
  ..moveTo(0, -0.5)
  ..quadraticBezierTo(0.45, -0.15, 0, 0.5)
  ..quadraticBezierTo(-0.45, -0.15, 0, -0.5)
  ..close();

/// Paints the mood art in the ring around the 170 px hero orb
/// ([_orbRadius] = 85). [time] is the 6 s loop progress 0..1.
class HeroWeatherPainter extends CustomPainter {
  HeroWeatherPainter({
    required this.mood,
    required this.time,
    required this.theme,
  });

  final Mood mood;

  /// 0..1 loop progress over 6 s.
  final double time;
  final MoodTheme theme;

  static const double _orbRadius = 85.0;

  final Paint _fill = Paint();
  final Paint _stroke = Paint()
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round;

  @override
  void paint(Canvas canvas, Size size) {
    final Offset center = Offset(size.width / 2, size.height / 2);
    final double seconds = time * 6.0;
    switch (mood) {
      case Mood.khush:
        _rays(canvas, center, seconds);
      case Mood.udaas:
        _heroRain(canvas, center, seconds);
      case Mood.ghussa:
        _heroStorm(canvas, center, seconds);
      case Mood.thakaHua:
        _heroNight(canvas, center, seconds);
      case Mood.pareshan:
        _heroFog(canvas, center, seconds);
      case Mood.purSukoon:
        _heroLeaves(canvas, center, seconds);
    }
  }

  @override
  bool shouldRepaint(covariant HeroWeatherPainter oldDelegate) {
    return oldDelegate.mood != mood ||
        oldDelegate.time != time ||
        oldDelegate.theme != theme;
  }

  /// Khush — slowly rotating sun rays plus twinkling sparkles.
  void _rays(Canvas canvas, Offset center, double seconds) {
    _stroke.color = theme.orbGlow.withValues(alpha: 0.6);
    _stroke.strokeWidth = 3;
    final double base = seconds * 0.12;
    for (int i = 0; i < 10; i++) {
      final double a = base + i * math.pi / 5;
      final Offset direction = Offset(math.cos(a), math.sin(a));
      canvas.drawLine(
        center + direction * (_orbRadius + 12),
        center + direction * (_orbRadius + 26),
        _stroke,
      );
    }
    for (int i = 0; i < 4; i++) {
      final double a = i * math.pi / 2 + 0.6;
      final double twinkle = 0.3 + 0.7 * math.sin(seconds * 1.6 + i * 2.1).abs();
      _fill.color = Colors.white.withValues(alpha: 0.8 * twinkle);
      final Offset pos = center + Offset(math.cos(a), math.sin(a)) * 108;
      canvas.drawCircle(pos, 2.5, _fill);
    }
  }

  /// Udaas — rain streaks falling around the orb, small cloud at top.
  void _heroRain(Canvas canvas, Offset center, double seconds) {
    // Cloud puff, top left of the orb.
    _fill.color = Colors.white.withValues(alpha: 0.45);
    canvas.drawCircle(center + const Offset(-58, -72), 14, _fill);
    canvas.drawCircle(center + const Offset(-42, -78), 17, _fill);
    canvas.drawCircle(center + const Offset(-26, -70), 12, _fill);

    // Rain streaks cycling down the ring.
    _stroke.color = theme.orbGlow.withValues(alpha: 0.55);
    _stroke.strokeWidth = 2;
    for (int i = 0; i < 8; i++) {
      final double a = i * math.pi / 4 + 0.3;
      final double fall = (seconds * 0.55 + i * 0.13) % 1.0;
      final double r = _orbRadius + 8 + fall * 22;
      final Offset pos = center + Offset(math.cos(a), math.sin(a)) * r;
      canvas.drawLine(pos, pos + const Offset(-2, 10), _stroke);
    }
  }

  /// Ghussa — a pulsing lightning bolt and rising embers.
  void _heroStorm(Canvas canvas, Offset center, double seconds) {
    final double pulse = 0.5 + 0.4 * math.sin(seconds * 2.2);
    final Path bolt = Path()
      ..moveTo(center.dx + 66, center.dy - 108)
      ..lineTo(center.dx + 54, center.dy - 82)
      ..lineTo(center.dx + 66, center.dy - 78)
      ..lineTo(center.dx + 50, center.dy - 48);
    _stroke.color = Colors.white.withValues(alpha: 0.85 * pulse);
    _stroke.strokeWidth = 3;
    canvas.drawPath(bolt, _stroke);

    // Rising embers.
    for (int i = 0; i < 5; i++) {
      final double a = i * math.pi * 2 / 5 + 0.8;
      final double rise = (seconds * 0.35 + i * 0.2) % 1.0;
      final Offset pos = center +
          Offset(math.cos(a), math.sin(a)) * 100 -
          Offset(0, rise * 22);
      final double flicker =
          0.4 + 0.6 * math.sin(seconds * 3.0 + i * 1.9).abs();
      _fill.color = theme.orbGlow.withValues(alpha: 0.9 * flicker);
      canvas.drawCircle(pos, 2.5, _fill);
    }
  }

  /// Thaka Hua — twinkling stars around the orb, one shooting star.
  void _heroNight(Canvas canvas, Offset center, double seconds) {
    for (int i = 0; i < 8; i++) {
      final double a = i * math.pi / 4 + 0.2;
      final double twinkle =
          0.25 + 0.75 * math.sin(seconds * 1.4 + i * 1.3).abs();
      _fill.color = Colors.white.withValues(alpha: 0.9 * twinkle);
      canvas.drawCircle(
        center + Offset(math.cos(a), math.sin(a)) * 102,
        i.isEven ? 2.4 : 1.6,
        _fill,
      );
    }
    // One shooting star per 6 s loop, crossing the top.
    final double local = seconds % 6.0;
    if (local > 4.2 && local < 5.1) {
      final double p = (local - 4.2) / 0.9;
      final Offset head = Offset(
        center.dx - 90 + p * 120,
        center.dy - 100 + p * 42,
      );
      const Offset direction = Offset(0.94, 0.34);
      _stroke.strokeWidth = 2;
      for (int i = 0; i < 4; i++) {
        final double a = (1.0 - i / 4) * 0.7 * (1.0 - p);
        _stroke.color = Colors.white.withValues(alpha: a);
        canvas.drawLine(
          head - direction * (i * 12.0),
          head - direction * ((i + 1) * 12.0),
          _stroke,
        );
      }
      _fill.color = Colors.white.withValues(alpha: 0.9);
      canvas.drawCircle(head, 2.0, _fill);
    }
  }

  /// Pareshan — soft fog wisps drifting across the orb.
  void _heroFog(Canvas canvas, Offset center, double seconds) {
    for (int i = 0; i < 3; i++) {
      final double x = center.dx + math.sin(seconds * 0.4 + i * 2.1) * 22;
      final double y = center.dy + (i - 1) * 46;
      _fill.color = theme.blobOne.withValues(alpha: 0.10);
      canvas.drawOval(
        Rect.fromCenter(center: Offset(x, y), width: 92, height: 26),
        _fill,
      );
    }
  }

  /// Pur-Sukoon — leaves slowly orbiting the orb.
  void _heroLeaves(Canvas canvas, Offset center, double seconds) {
    for (int i = 0; i < 5; i++) {
      final double a = i * math.pi * 2 / 5 + seconds * 0.1;
      final Offset pos = center +
          Offset(math.cos(a) * 100, math.sin(a) * 100) +
          Offset(0, math.sin(seconds + i * 1.7) * 6);
      canvas.save();
      canvas.translate(pos.dx, pos.dy);
      canvas.rotate(seconds * 0.5 + i);
      canvas.scale(9, 9);
      _fill.color = (i.isEven ? theme.orbGlow : theme.orbBase)
          .withValues(alpha: 0.8);
      canvas.drawPath(_heroLeafPath, _fill);
      canvas.restore();
    }
  }
}

import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../models/mood.dart';
import '../theme/mood_theme.dart';

/// Ambient mood layer (v4.2) — the living sky behind the glass.
///
/// The flat 2D cartoon Lottie vectors are GONE (the flat yellow
/// sun and flat blue moon sat small behind the orb and clashed
/// with the 3D photorealistic liquid glass orbs, and Udaas /
/// Ghussa showed nothing at all). Every weather element is now a
/// realistic 3D transparent PNG overlay (chroma-keyed from
/// generated art, exactly like the hero orbs) placed FULL-SCREEN
/// edge-to-edge with [Positioned.fill] inside the background
/// [Stack] — never a small sticker behind the orb — and animated
/// at 60 fps by one repeating [AnimationController] driving an
/// [AnimatedBuilder] (drifting, pulsing, falling, twinkling).
/// Nothing here is drawn with CustomPainter, no flat Material
/// icon is used, and nothing is a video:
///
/// * Khush — a bright realistic 3D golden sun (PNG) in the
///   top-right corner over a volumetric RadialGradient sunbeam
///   glow + lens-flare bokeh, slowly pulsing.
/// * Udaas — a realistic 3D dark-blue storm-cloud bank (PNG)
///   spanning the very top edge, visible diagonal rain streaks
///   falling across the entire background, plus the periodic
///   screen-wide lightning flash (in [LiveAtmosphereBackground]).
/// * Ghussa — a realistic glowing fire band (PNG) along the
///   bottom edge with a warm flame glow, glowing ember sprites
///   rising along the bottom and side edges, and warm-tinted
///   smoke wisps drifting low.
/// * Thaka Hua — a realistic glowing 3D crescent moon (PNG) in
///   the top-left corner, scattered twinkling stars across the
///   upper background, and an occasional glowing shooting star
///   streaking across the top.
/// * Pareshan — layered drifting 3D fog/mist banks (PNG) moving
///   slowly across the whole screen with dim diffused light
///   beams.
/// * Pur-Sukoon — a realistic 3D pink cherry-blossom branch
///   (PNG) extending from the top-right corner with soft pink
///   petal sprites drifting diagonally across the entire screen.
///
/// The whole layer lives in [IgnorePointer], so it never blocks
/// taps and never darkens the screen. Every [Image.asset] has an
/// errorBuilder: on a fresh pull (before the delivered overlay
/// PNGs are placed) the layer falls back to the mesh gradient +
/// radial glows, never a broken image or a crash.
class AmbientLayer extends StatefulWidget {
  const AmbientLayer({
    super.key,
    required this.mood,
    required this.theme,
  });

  final Mood mood;
  final MoodTheme theme;

  @override
  State<AmbientLayer> createState() => _AmbientLayerState();
}

class _AmbientLayerState extends State<AmbientLayer>
    with SingleTickerProviderStateMixin {
  /// One slow clock (60 s per cycle) for every drift, fall,
  /// twinkle and pulse in the layer. Particle speeds are
  /// expressed as cycles per clock, so a rain streak at speed 50
  /// falls once every 1.2 s while a petal at speed 5 takes 12 s
  /// to cross the screen. A single controller (no Timers) means
  /// nothing is left pending when the widget is disposed.
  late final AnimationController _drift;

  /// Seeded particle specs for the active mood, rebuilt when the
  /// mood changes. Deterministic per mood, so the sky never
  /// jumps on a rebuild.
  List<_FallSpec> _falls = const <_FallSpec>[];
  List<_StarSpec> _stars = const <_StarSpec>[];

  @override
  void initState() {
    super.initState();
    _drift = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 60),
    )..repeat();
    _buildSpecs();
  }

  @override
  void didUpdateWidget(covariant AmbientLayer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.mood != oldWidget.mood) _buildSpecs();
  }

  @override
  void dispose() {
    _drift.dispose();
    super.dispose();
  }

  void _buildSpecs() {
    final math.Random rand =
        math.Random(widget.mood.index * 7919 + 13);
    switch (widget.mood) {
      case Mood.udaas:
        _falls = List<_FallSpec>.generate(
            18, (_) => _FallSpec.rain(rand));
        _stars = const <_StarSpec>[];
      case Mood.ghussa:
        _falls = List<_FallSpec>.generate(
            12, (_) => _FallSpec.ember(rand));
        _stars = const <_StarSpec>[];
      case Mood.purSukoon:
        _falls = List<_FallSpec>.generate(
            10, (_) => _FallSpec.petal(rand));
        _stars = const <_StarSpec>[];
      case Mood.thakaHua:
        _falls = const <_FallSpec>[];
        _stars = List<_StarSpec>.generate(
            14, (_) => _StarSpec.random(rand));
      default:
        _falls = const <_FallSpec>[];
        _stars = const <_StarSpec>[];
    }
  }

  /// One overlay PNG, or nothing when the file is missing (fresh
  /// pull) — the errorBuilder keeps the sky graceful.
  Widget _overlay(
    String? asset, {
    double? width,
    double? height,
    BoxFit fit = BoxFit.contain,
    double opacity = 1.0,
  }) {
    if (asset == null) return const SizedBox.shrink();
    final Widget image = Image.asset(
      asset,
      width: width,
      height: height,
      fit: fit,
      errorBuilder: (context, error, stackTrace) =>
          const SizedBox.shrink(),
    );
    if (opacity >= 1.0) return image;
    return Opacity(opacity: opacity, child: image);
  }

  /// A soft radial glow — a blurred radial gradient, never a hard
  /// disc. The volumetric light for the sun, the moon halo, the
  /// ember glow and the mist glow.
  Widget _radialGlow({
    required Color color,
    required double size,
    double opacity = 0.4,
    double? top,
    double? bottom,
    double? left,
    double? right,
  }) {
    return Positioned(
      top: top,
      bottom: bottom,
      left: left,
      right: right,
      width: size,
      height: size,
      child: IgnorePointer(
        child: Container(
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: RadialGradient(
              colors: [
                color.withValues(alpha: opacity),
                color.withValues(alpha: opacity * 0.32),
                color.withValues(alpha: 0.0),
              ],
              stops: const <double>[0.0, 0.55, 1.0],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final Size screen = MediaQuery.sizeOf(context);
    final double w = screen.width;
    final double h = screen.height;

    return IgnorePointer(
      child: AnimatedBuilder(
        animation: _drift,
        builder: (context, child) {
          final double t = _drift.value;
          return Stack(
            children: <Widget>[
              // Soft radial glow behind the orb — the lens flare
              // for Khush, the ember glow for Ghussa (low, warm),
              // the mist glow for the others.
              _orbGlow(w, h),
              ..._moodLayers(t, w, h),
            ],
          );
        },
      ),
    );
  }

  Widget _orbGlow(double w, double h) {
    final double glowSize = (w * 0.86).clamp(240.0, 360.0);
    final double glowTop =
        widget.mood == Mood.ghussa ? h - glowSize - 40 : 24.0;
    return _radialGlow(
      color: widget.theme.orbGlow,
      size: glowSize,
      opacity: 0.38,
      top: glowTop,
      left: (w - glowSize) / 2,
    );
  }

  List<Widget> _moodLayers(double t, double w, double h) {
    switch (widget.mood) {
      case Mood.khush:
        return _khushLayers(t, w, h);
      case Mood.udaas:
        return _udaasLayers(t, w, h);
      case Mood.ghussa:
        return _ghussaLayers(t, w, h);
      case Mood.thakaHua:
        return _thakaLayers(t, w, h);
      case Mood.pareshan:
        return _pareshanLayers(t, w, h);
      case Mood.purSukoon:
        return _sukoonLayers(t, w, h);
    }
  }

  // -- Khush: 3D golden sun + volumetric sunbeams, top-right. --
  List<Widget> _khushLayers(double t, double w, double h) {
    // Volumetric sunbeam glow radiating from the top-right
    // corner (RadialGradient light rays + lens flare, never a
    // flat yellow circle with lines).
    final double glowSize = (w * 1.15).clamp(320.0, 520.0);
    final double pulse = 1.0 + 0.03 * math.sin(t * math.pi * 2 * 15);
    final double sunSize = (w * 0.72).clamp(240.0, 340.0);
    return <Widget>[
      Positioned(
        top: -glowSize * 0.42,
        right: -glowSize * 0.42,
        width: glowSize,
        height: glowSize,
        child: Container(
          decoration: const BoxDecoration(
            shape: BoxShape.circle,
            gradient: RadialGradient(
              colors: <Color>[
                Color(0x8CFFC46B),
                Color(0x33FFC46B),
                Color(0x00FFC46B),
              ],
              stops: <double>[0.0, 0.5, 1.0],
            ),
          ),
        ),
      ),
      // The realistic 3D sun itself, slowly pulsing.
      Positioned(
        top: -sunSize * 0.12,
        right: -sunSize * 0.16,
        width: sunSize,
        height: sunSize,
        child: Transform.scale(
          scale: pulse,
          alignment: Alignment.topRight,
          child: _overlay(widget.theme.ambientOverlay),
        ),
      ),
    ];
  }

  // -- Udaas: storm clouds across the top + diagonal rain. --
  List<Widget> _udaasLayers(double t, double w, double h) {
    final double sway = 14.0 * math.sin(t * math.pi * 2);
    final List<Widget> layers = <Widget>[
      // Dark-blue storm clouds spanning the very top edge.
      Positioned(
        top: -12,
        left: -24 + sway,
        right: -24 - sway,
        height: h * 0.26,
        child: _overlay(
          widget.theme.ambientOverlay,
          fit: BoxFit.cover,
          opacity: 0.95,
        ),
      ),
    ];
    // Visible diagonal rain streaks falling across the entire
    // background (sprite PNGs, never drawn lines).
    for (final _FallSpec spec in _falls) {
      final double p = (t * spec.speed + spec.phase) % 1.0;
      final double top = p * (h + 160) - 80;
      final double left = spec.x * w + top * 0.16;
      layers.add(
        Positioned(
          top: top,
          left: left,
          width: 10,
          height: 68,
          child: Opacity(
            opacity: spec.opacity,
            child: _overlay(widget.theme.ambientSprite, fit: BoxFit.fill),
          ),
        ),
      );
    }
    return layers;
  }

  // -- Ghussa: fire band + rising embers + warm smoke. --
  List<Widget> _ghussaLayers(double t, double w, double h) {
    final double flicker =
        0.92 + 0.08 * math.sin(t * math.pi * 2 * 30);
    final List<Widget> layers = <Widget>[
      // Warm flame glow rising from the bottom edge.
      Positioned(
        bottom: -h * 0.08,
        left: -w * 0.2,
        right: -w * 0.2,
        height: h * 0.5,
        child: Container(
          decoration: const BoxDecoration(
            gradient: RadialGradient(
              center: Alignment.bottomCenter,
              radius: 0.85,
              colors: <Color>[
                Color(0x80FF6B5E),
                Color(0x26FF6B5E),
                Color(0x00FF6B5E),
              ],
              stops: <double>[0.0, 0.55, 1.0],
            ),
          ),
        ),
      ),
      // Warm smoke wisps drifting low, tinted by the fire.
      Positioned(
        bottom: h * 0.10,
        left: -w * 0.25,
        width: w * 1.5,
        height: h * 0.26,
        child: Opacity(
          opacity: 0.30,
          child: ColorFiltered(
            colorFilter: const ColorFilter.mode(
              Color(0xFFE8A49B),
              BlendMode.multiply,
            ),
            child: _overlay(
              'assets/overlays/fog_bank.png',
              fit: BoxFit.cover,
            ),
          ),
        ),
      ),
      // The realistic glowing fire band along the bottom edge,
      // flickering gently.
      Positioned(
        bottom: -6,
        left: -24,
        right: -24,
        height: h * 0.24,
        child: Opacity(
          opacity: flicker,
          child: _overlay(
            widget.theme.ambientOverlay,
            fit: BoxFit.cover,
          ),
        ),
      ),
    ];
    // Glowing ember sprites rising along the bottom and side
    // edges, fading in and out as they climb.
    for (final _FallSpec spec in _falls) {
      final double p = (t * spec.speed + spec.phase) % 1.0;
      final double top = h - p * h * 0.8 + 40;
      final double left = spec.x * w +
          math.sin((t * 1.5 + spec.phase) * math.pi * 2) * spec.sway;
      final double fade = p < 0.15
          ? p / 0.15
          : (p > 0.7 ? (1.0 - p) / 0.3 : 1.0);
      final double size = spec.size * (0.7 + 0.6 * p);
      layers.add(
        Positioned(
          top: top,
          left: left,
          width: size,
          height: size,
          child: Opacity(
            opacity: (fade * spec.opacity).clamp(0.0, 1.0),
            child: _overlay(widget.theme.ambientSprite),
          ),
        ),
      );
    }
    return layers;
  }

  // -- Thaka Hua: 3D crescent moon + twinkling + shooting stars. --
  List<Widget> _thakaLayers(double t, double w, double h) {
    final double pulse = 1.0 + 0.02 * math.sin(t * math.pi * 2 * 10);
    final double moonSize = (w * 0.62).clamp(220.0, 300.0);
    final List<Widget> layers = <Widget>[
      // Moon halo glow, top-left.
      _radialGlow(
        color: const Color(0xFFFFE9A8),
        size: (w * 0.9).clamp(280.0, 420.0),
        opacity: 0.30,
        top: -120,
        left: -120,
      ),
      // The realistic glowing 3D crescent moon, top-left.
      Positioned(
        top: -moonSize * 0.10,
        left: -moonSize * 0.12,
        width: moonSize,
        height: moonSize,
        child: Transform.scale(
          scale: pulse,
          alignment: Alignment.topLeft,
          child: _overlay(widget.theme.ambientOverlay),
        ),
      ),
    ];
    // Scattered twinkling stars across the upper background.
    for (final _StarSpec spec in _stars) {
      final double twinkle = 0.5 +
          0.5 * math.sin((t * spec.cycles + spec.phase) * math.pi * 2);
      layers.add(
        Positioned(
          top: spec.y * h,
          left: spec.x * w,
          width: spec.size,
          height: spec.size,
          child: Opacity(
            opacity: 0.2 + 0.8 * twinkle * twinkle,
            child: _overlay(widget.theme.ambientSprite),
          ),
        ),
      );
    }
    // Occasional glowing shooting star streaking across the top
    // (the diagonal streak sprite, rotated to a shallow angle).
    // One crossing every ~9 s, visible for the first ~16% of it.
    final double q = (t * (60.0 / 9.0) + 0.3) % 1.0;
    if (q < 0.16) {
      final double u = q / 0.16;
      layers.add(
        Positioned(
          top: (0.04 + u * 0.13) * h,
          left: (0.88 - u * 0.7) * w,
          width: 110,
          height: 20,
          child: Opacity(
            opacity: math.sin(u * math.pi) * 0.9,
            child: Transform.rotate(
              angle: -0.5,
              child: _overlay(
                'assets/overlays/sprite_rain.png',
                fit: BoxFit.fill,
              ),
            ),
          ),
        ),
      );
    }
    return layers;
  }

  // -- Pareshan: layered drifting fog + dim light beams. --
  List<Widget> _pareshanLayers(double t, double w, double h) {
    final double driftA = math.sin(t * math.pi * 2 * 2) * w * 0.06;
    final double driftB =
        math.sin(t * math.pi * 2 * 2 + math.pi) * w * 0.06;
    final double breathe = 0.5 + 0.5 * math.sin(t * math.pi * 2 * 2);
    return <Widget>[
      // Dim diffused light beams behind the fog.
      Positioned(
        top: -h * 0.1,
        left: w * 0.18,
        width: 90,
        height: h * 1.2,
        child: Transform.rotate(
          angle: 0.42,
          child: Opacity(
            opacity: 0.08 + 0.06 * breathe,
            child: Container(
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: <Color>[
                    Color(0xFFFFFFFF),
                    Color(0x00FFFFFF),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
      Positioned(
        top: -h * 0.1,
        left: w * 0.58,
        width: 70,
        height: h * 1.2,
        child: Transform.rotate(
          angle: 0.42,
          child: Opacity(
            opacity: 0.06 + 0.05 * (1.0 - breathe),
            child: Container(
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: <Color>[
                    Color(0xFFFFFFFF),
                    Color(0x00FFFFFF),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
      // Two layered fog banks drifting slowly in opposite
      // directions across the whole screen.
      Positioned(
        top: h * 0.10,
        left: -w * 0.25 + driftA,
        width: w * 1.5,
        height: h * 0.34,
        child: _overlay(
          widget.theme.ambientOverlay,
          fit: BoxFit.cover,
          opacity: 0.55,
        ),
      ),
      Positioned(
        top: h * 0.48,
        left: -w * 0.25 + driftB,
        width: w * 1.5,
        height: h * 0.34,
        child: _overlay(
          widget.theme.ambientOverlay,
          fit: BoxFit.cover,
          opacity: 0.45,
        ),
      ),
    ];
  }

  // -- Pur-Sukoon: sakura branch + drifting petals. --
  List<Widget> _sukoonLayers(double t, double w, double h) {
    final double branchSize = (w * 0.88).clamp(300.0, 430.0);
    final double sway = 0.015 * math.sin(t * math.pi * 2 * 3);
    final List<Widget> layers = <Widget>[
      // The realistic 3D sakura branch extending from the
      // top-right corner, swaying gently in the breeze.
      Positioned(
        top: -branchSize * 0.08,
        right: -branchSize * 0.12,
        width: branchSize,
        height: branchSize * 0.67,
        child: Transform.rotate(
          angle: sway,
          alignment: Alignment.topRight,
          child: _overlay(widget.theme.ambientOverlay),
        ),
      ),
    ];
    // Soft pink petals drifting diagonally across the entire
    // screen, swaying as they fall.
    for (final _FallSpec spec in _falls) {
      final double p = (t * spec.speed + spec.phase) % 1.0;
      final double top = p * (h + 120) - 60;
      final double left = spec.x * w +
          math.sin((t * 2.0 + spec.phase) * math.pi * 2) * spec.sway +
          top * 0.22;
      layers.add(
        Positioned(
          top: top,
          left: left,
          width: spec.size,
          height: spec.size,
          child: Transform.rotate(
            angle: (spec.phase + t * spec.rotSpeed) * math.pi * 2,
            child: Opacity(
              opacity: spec.opacity,
              child: _overlay(widget.theme.ambientSprite),
            ),
          ),
        ),
      );
    }
    return layers;
  }
}

/// One falling / rising particle: a rain streak, a petal, or an
/// ember. [speed] is cycles per 60 s clock (rain ~50 = a 1.2 s
/// fall; a petal ~5 = a 12 s drift). [sway] is the horizontal
/// wobble in pixels; [rotSpeed] is rotations per clock.
class _FallSpec {
  const _FallSpec({
    required this.x,
    required this.phase,
    required this.speed,
    required this.size,
    required this.opacity,
    required this.sway,
    required this.rotSpeed,
    required this.driftX,
  });

  factory _FallSpec.rain(math.Random rand) {
    return _FallSpec(
      x: rand.nextDouble(),
      phase: rand.nextDouble(),
      speed: 45 + rand.nextDouble() * 25,
      size: 0,
      opacity: 0.45 + rand.nextDouble() * 0.4,
      sway: 0,
      rotSpeed: 0,
      driftX: 0.16,
    );
  }

  factory _FallSpec.ember(math.Random rand) {
    return _FallSpec(
      x: rand.nextDouble(),
      phase: rand.nextDouble(),
      speed: 6 + rand.nextDouble() * 4,
      size: 14 + rand.nextDouble() * 10,
      opacity: 0.75 + rand.nextDouble() * 0.25,
      sway: 14 + rand.nextDouble() * 12,
      rotSpeed: 0,
      driftX: 0,
    );
  }

  factory _FallSpec.petal(math.Random rand) {
    return _FallSpec(
      x: rand.nextDouble(),
      phase: rand.nextDouble(),
      speed: 4 + rand.nextDouble() * 3,
      size: 16 + rand.nextDouble() * 12,
      opacity: 0.6 + rand.nextDouble() * 0.35,
      sway: 20 + rand.nextDouble() * 14,
      rotSpeed: 0.4 + rand.nextDouble() * 0.8,
      driftX: 0.22,
    );
  }

  /// Horizontal start, 0..1 of the screen width.
  final double x;

  /// Start offset in the cycle, 0..1.
  final double phase;

  /// Cycles per 60 s clock.
  final double speed;

  /// Display size in pixels (0 = sized by the layout).
  final double size;

  /// Base opacity, 0..1.
  final double opacity;

  /// Horizontal wobble amplitude in pixels.
  final double sway;

  /// Rotations per 60 s clock (petals only).
  final double rotSpeed;

  /// Horizontal drift per fall, as a fraction of the width.
  final double driftX;
}

/// One twinkling star: a fixed spot in the upper sky whose
/// opacity breathes on its own cycle.
class _StarSpec {
  factory _StarSpec.random(math.Random rand) {
    return _StarSpec(
      x: rand.nextDouble(),
      y: 0.02 + rand.nextDouble() * 0.43,
      phase: rand.nextDouble(),
      cycles: 6 + rand.nextDouble() * 8,
      size: 10 + rand.nextDouble() * 12,
    );
  }

  const _StarSpec({
    required this.x,
    required this.y,
    required this.phase,
    required this.cycles,
    required this.size,
  });

  /// Position, 0..1 of the screen width / height.
  final double x;
  final double y;

  /// Start offset in the cycle, 0..1.
  final double phase;

  /// Twinkle cycles per 60 s clock.
  final double cycles;

  /// Display size in pixels.
  final double size;
}

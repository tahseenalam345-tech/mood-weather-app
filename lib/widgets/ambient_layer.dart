import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import '../models/mood.dart';
import '../theme/mood_theme.dart';
import 'cosmos_night.dart';
import 'rain_canvas.dart';

/// Ambient mood layer (v4.4) — the living sky behind the glass.
///
/// v4.2 replaced the flat 2D cartoon Lottie vectors with realistic
/// 3D transparent PNG overlays placed FULL-SCREEN edge-to-edge.
/// v4.3 blends them in properly, because the overlays still read
/// as static cut-outs with rough edges.
/// v4.4 rebuilds the Thaka Hua night as a real-time GPU cosmos:
///
/// * Khush — the sun PNG is GONE (its chroma-keyed rays kept a
///   greenish jagged fringe). The sun is now a pure radial golden
///   glow + slowly rotating volumetric sunbeam rays
///   (SweepGradient wedges, faded out by a radial ShaderMask, so
///   there are zero hard edges) + gently floating golden bokeh
///   dust. No PNG at all, nothing to fringe.
/// * Udaas — the storm clouds are wrapped in a vertical
///   ShaderMask (opaque at the top, dissolving to transparent at
///   the bottom) so they melt into the misty blue sky instead of
///   ending in a hard strip; the rain is a real CustomPainter
///   field ([RainCanvas] — the old sprite was too faint to see);
///   and the lightning now glows *inside* the clouds (a
///   white-blue radial flash behind the cloud layer, synced with
///   the screen-wide flash).
/// * Ghussa — the flame band's top is faded with a vertical
///   ShaderMask so it blends into the smoke, and the embers and
///   flame aura sit *behind* the solid frosted-glass bottom nav
///   (see [_BottomNav]), never over the icons.
/// * Thaka Hua — the night is now a real-time GPU cosmos
///   ([CosmosNight], `shaders/cosmos_night.frag`): deep obsidian
///   gradient, drifting nebula dust, a 3-layer procedural
///   starfield and a shooting star every ~4.2 s — 100%
///   procedural, zero cartoon icons. The moon is a small
///   realistic crescent (16% of the screen width, top-left below
///   the status bar) in a silver-blue halo, and a distant ringed
///   planet hangs near the upper-right horizon at ~25% opacity.
/// * Pareshan — three translucent fog banks slide continuously in
///   opposite directions at different speeds (an infinite
///   marquee of two mirrored copies, so the drift never jumps),
///   with dim diffused light beams behind them.
/// * Pur-Sukoon — PERFECT as it is (sakura branch + drifting
///   petals). Not touched.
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
    this.lightningFlash,
  });

  final Mood mood;
  final MoodTheme theme;

  /// Udaas lightning flash (0.0 → 0.25 → 0.0 double-blink),
  /// owned by [LiveAtmosphereBackground]. The internal cloud
  /// glow reads this so the lightning inside the clouds fires in
  /// perfect sync with the screen-wide flash. Null for every
  /// other mood (and in tests that pump this layer alone).
  final Animation<double>? lightningFlash;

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
  List<_BokehSpec> _bokeh = const <_BokehSpec>[];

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
      case Mood.khush:
        _falls = const <_FallSpec>[];
        _bokeh = List<_BokehSpec>.generate(
            10, (_) => _BokehSpec.random(rand));
      case Mood.ghussa:
        _falls = List<_FallSpec>.generate(
            12, (_) => _FallSpec.ember(rand));
        _bokeh = const <_BokehSpec>[];
      case Mood.purSukoon:
        _falls = List<_FallSpec>.generate(
            10, (_) => _FallSpec.petal(rand));
        _bokeh = const <_BokehSpec>[];
      default:
        _falls = const <_FallSpec>[];
        _bokeh = const <_BokehSpec>[];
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

  /// Fades a child vertically with a [ShaderMask] (dstIn): the
  /// child is fully visible at [opaqueEdge] and dissolves to
  /// nothing at [clearEdge]. Used to melt the storm clouds into
  /// the sky (opaque top → clear bottom) and the flames into the
  /// smoke (opaque bottom → clear top) — no hard cut-out strips.
  Widget _verticalFade({
    required Widget child,
    required Alignment opaqueEdge,
    required Alignment clearEdge,
    double holdUntil = 0.55,
  }) {
    return ShaderMask(
      shaderCallback: (Rect bounds) => LinearGradient(
        begin: opaqueEdge,
        end: clearEdge,
        colors: const <Color>[
          Colors.white,
          Colors.white,
          Colors.transparent,
        ],
        stops: <double>[0.0, holdUntil, 1.0],
      ).createShader(bounds),
      blendMode: BlendMode.dstIn,
      child: child,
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

  // -- Khush: pure-gradient golden sun + rotating sunbeams + bokeh.
  //
  // v4.3 — NO sun PNG. The v4.2 sun_3d.png kept a greenish
  // jagged fringe around its rays no matter how it was keyed, so
  // the sun is built from gradients only: a radial golden glow,
  // a bright core, slowly rotating volumetric sunbeam rays
  // (SweepGradient wedges faded out by a radial ShaderMask), and
  // floating golden bokeh dust. Gradients have no edges to
  // fringe — the sun is borderless by construction.
  List<Widget> _khushLayers(double t, double w, double h) {
    final double glowSize = (w * 1.15).clamp(320.0, 520.0);
    final double raysSize = (w * 1.5).clamp(420.0, 680.0);
    // One slow rotation per 60 s clock + a gentle breathing
    // pulse, so the beams are always visibly alive.
    final double rayAngle = t * math.pi * 2;
    final double rayPulse = 0.82 + 0.18 * math.sin(t * math.pi * 2 * 6);
    final double coreSize = (w * 0.34).clamp(120.0, 170.0);
    final double corePulse = 1.0 + 0.03 * math.sin(t * math.pi * 2 * 15);
    final List<Widget> layers = <Widget>[
      // Volumetric sunbeam glow radiating from the top-right
      // corner — a pure radial gradient, never a flat circle.
      Positioned(
        key: const ValueKey<String>('khush_sun_glow'),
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
      // Rotating volumetric sunbeam rays: SweepGradient wedges
      // with deliberately uneven brightness (so the rotation is
      // visible — a perfectly even fan would look identical at
      // any angle), faded out towards the edges by a radial
      // ShaderMask so the rays dissolve into the sky.
      Positioned(
        key: const ValueKey<String>('khush_sun_rays'),
        top: -raysSize * 0.42,
        right: -raysSize * 0.42,
        width: raysSize,
        height: raysSize,
        child: Opacity(
          opacity: rayPulse,
          child: Transform.rotate(
            angle: rayAngle,
            alignment: Alignment.center,
            child: ShaderMask(
              shaderCallback: (Rect bounds) => const RadialGradient(
                colors: <Color>[
                  Colors.white,
                  Colors.white,
                  Colors.transparent,
                ],
                stops: <double>[0.0, 0.45, 1.0],
              ).createShader(bounds),
              blendMode: BlendMode.dstIn,
              child: Container(
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: SweepGradient(
                    colors: _sunbeamColors(),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
      // The bright sun core itself — a white-gold radial disc
      // with no edge at all, slowly pulsing.
      Positioned(
        top: -coreSize * 0.18,
        right: -coreSize * 0.10,
        width: coreSize,
        height: coreSize,
        child: Transform.scale(
          scale: corePulse,
          alignment: Alignment.topRight,
          child: Container(
            decoration: const BoxDecoration(
              shape: BoxShape.circle,
              gradient: RadialGradient(
                colors: <Color>[
                  Color(0xE6FFF6DB),
                  Color(0xB3FFD98A),
                  Color(0x59FFC46B),
                  Color(0x00FFC46B),
                ],
                stops: <double>[0.0, 0.35, 0.7, 1.0],
              ),
            ),
          ),
        ),
      ),
    ];
    // Gently floating golden bokeh dust particles.
    for (final _BokehSpec spec in _bokeh) {
      final double p = (t * spec.speed + spec.phase) % 1.0;
      final double top = h - p * h * 0.75;
      final double left = spec.x * w +
          math.sin((t * 2.0 + spec.phase) * math.pi * 2) * spec.sway;
      layers.add(
        Positioned(
          key: ValueKey<String>('khush_bokeh_${spec.phase}'),
          top: top,
          left: left,
          width: spec.size,
          height: spec.size,
          child: Opacity(
            opacity: (math.sin(p * math.pi) * spec.opacity)
                .clamp(0.0, 1.0),
            child: Container(
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: RadialGradient(
                  colors: <Color>[
                    const Color(0xFFFFE9A8).withValues(alpha: 0.95),
                    const Color(0xFFFFC46B).withValues(alpha: 0.45),
                    const Color(0xFFFFC46B).withValues(alpha: 0.0),
                  ],
                  stops: const <double>[0.0, 0.55, 1.0],
                ),
              ),
            ),
          ),
        ),
      );
    }
    return layers;
  }

  /// Twelve sunbeam wedges with deliberately uneven brightness
  /// (0.34 / 0.14 / 0.26 / 0.10 repeating), so the slow rotation
  /// is visible — a perfectly even fan would look identical at
  /// any angle. Transparent between the wedges.
  List<Color> _sunbeamColors() {
    const List<double> alphas = <double>[0.34, 0.14, 0.26, 0.10];
    final List<Color> colors = <Color>[];
    for (int i = 0; i < 12; i++) {
      colors.add(
          const Color(0xFFFFC46B).withValues(alpha: alphas[i % 4]));
      colors.add(const Color(0x00FFC46B));
    }
    return colors;
  }

  // -- Udaas: soft-blended storm clouds + real rain + internal
  // lightning. --
  List<Widget> _udaasLayers(double t, double w, double h) {
    final double sway = 14.0 * math.sin(t * math.pi * 2);
    final List<Widget> layers = <Widget>[
      // Dark-blue storm clouds spanning the very top edge,
      // wrapped in a vertical ShaderMask so they dissolve softly
      // into the misty blue sky instead of ending in a hard
      // cut-out strip.
      Positioned(
        top: -12,
        left: -24 + sway,
        right: -24 - sway,
        height: h * 0.26,
        child: _verticalFade(
          opaqueEdge: Alignment.topCenter,
          clearEdge: Alignment.bottomCenter,
          holdUntil: 0.55,
          child: _overlay(
            widget.theme.ambientOverlay,
            fit: BoxFit.cover,
            opacity: 0.95,
          ),
        ),
      ),
    ];
    // Lightning *inside* the clouds: a bright white-blue radial
    // glow on top of the cloud layer, driven by the same flash
    // animation as the screen-wide flash, so the clouds light up
    // from within in perfect sync.
    if (widget.lightningFlash != null) {
      layers.add(
        Positioned(
          top: -h * 0.06,
          left: w * 0.05,
          width: w * 0.7,
          height: h * 0.34,
          child: AnimatedBuilder(
            animation: widget.lightningFlash!,
            builder: (context, child) {
              final double f = widget.lightningFlash!.value;
              return Opacity(
                opacity: (f * 2.4).clamp(0.0, 0.6),
                child: Container(
                  decoration: const BoxDecoration(
                    gradient: RadialGradient(
                      center: Alignment(0.1, -0.3),
                      radius: 0.9,
                      colors: <Color>[
                        Color(0xFFEAF3FF),
                        Color(0x99BFD4F2),
                        Color(0x00BFD4F2),
                      ],
                      stops: <double>[0.0, 0.45, 1.0],
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      );
    }
    // Real animated falling rain: continuous angled translucent
    // streaks falling from inside the clouds across the entire
    // screen (CustomPainter, authorised for this rain).
    layers.add(
      Positioned.fill(
        child: RainCanvas(time: t),
      ),
    );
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
      // Their top edge is faded softly so the smoke melts into
      // the sky instead of ending in a hard horizontal line.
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
            child: _verticalFade(
              opaqueEdge: Alignment.bottomCenter,
              clearEdge: Alignment.topCenter,
              holdUntil: 0.2,
              child: _overlay(
                'assets/overlays/fog_bank.png',
                fit: BoxFit.cover,
              ),
            ),
          ),
        ),
      ),
      // The realistic glowing fire band along the bottom edge,
      // flickering gently — its top faded softly with a vertical
      // ShaderMask so it blends into the smoke and wind instead
      // of ending in a hard strip, and it stays *behind* the
      // solid frosted-glass bottom nav bar. Tall enough that its
      // fade zone overlaps the smoke's bottom edge, so no white
      // gap opens between smoke and flames.
      Positioned(
        bottom: -6,
        left: -24,
        right: -24,
        height: h * 0.30,
        child: Opacity(
          opacity: flicker,
          child: _verticalFade(
            opaqueEdge: Alignment.bottomCenter,
            clearEdge: Alignment.topCenter,
            holdUntil: 0.5,
            child: _overlay(
              widget.theme.ambientOverlay,
              fit: BoxFit.cover,
            ),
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

  // -- Thaka Hua: real-time GPU deep universe (v4.4). --
  //
  // The sky is a fragment shader (CosmosNight): deep obsidian
  // cosmos, drifting nebula dust, a 3-layer procedural starfield
  // and a periodic shooting star — 100% procedural, zero cartoon
  // icons. The old moon_3d.png (rendered at 62% of the screen
  // width) and the literal 5-point star sprites are gone. The
  // moon is now a small realistic crescent (16% of the screen
  // width, top-left below the status bar with SafeArea padding)
  // and a distant ringed planet hangs near the upper-right
  // horizon at ~25% opacity. The moon PNG has verified-clean
  // alpha (0.32% green fringe), so no dark box edges show — the
  // clean alpha does the work the spec's BlendMode.screen was
  // guarding — and the silver-blue halo behind it gives the
  // rim-light glow.
  List<Widget> _thakaLayers(double t, double w, double h) {
    // SafeArea top inset (status bar / notch) — the moon sits
    // below the app bar (whose leading music button occupies the
    // top-left corner), so nothing collides with it.
    final double topInset = MediaQuery.paddingOf(context).top;
    final double moonWidth = w * 0.16;
    // The crescent PNG is 1024x683 (1.5:1).
    final double moonHeight = moonWidth / 1.5;
    final double moonTop = topInset + 64.0;
    final double moonLeft = 16.0;
    // Gentle floating motion: ±4 px on a 30 s period.
    final double floatY = 4.0 * math.sin(t * math.pi * 2 * 2);
    final double planetWidth = w * 0.22;
    final double planetHeight = planetWidth / 1.5;
    final double glowSize = moonWidth * 2.4;
    return <Widget>[
      // 1. The GPU cosmos shader, full-screen, behind everything.
      // If the shader cannot load on this platform, CosmosNight
      // renders nothing and the obsidian mesh gradient underneath
      // still shows — never a crash, never a black screen.
      Positioned.fill(
        key: const ValueKey<String>('thaka_cosmos'),
        child: CosmosNight(time: t),
      ),
      // 2. Soft silver-blue halo behind the moon — the rim-light
      // glow that melts the crescent into the night sky.
      _radialGlow(
        color: const Color(0xFFBFD4FF),
        size: glowSize,
        opacity: 0.25,
        top: moonTop + moonHeight / 2 - glowSize / 2 + floatY,
        left: moonLeft + moonWidth / 2 - glowSize / 2,
      ),
      // 3. The realistic 3D crescent moon, small and properly
      // scaled: 16% of the screen width.
      Positioned(
        key: const ValueKey<String>('thaka_moon'),
        top: moonTop + floatY,
        left: moonLeft,
        width: moonWidth,
        height: moonHeight,
        child: _overlay(widget.theme.ambientOverlay),
      ),
      // 4. A distant ringed planet near the upper-right horizon,
      // softly blurred and at ~25% opacity, for depth — it must
      // never distract from the center liquid orb.
      Positioned(
        key: const ValueKey<String>('thaka_planet'),
        top: h * 0.11,
        right: 16.0,
        width: planetWidth,
        height: planetHeight,
        child: ImageFiltered(
          imageFilter: ui.ImageFilter.blur(sigmaX: 1.5, sigmaY: 1.5),
          child: Opacity(
            opacity: 0.25,
            child: _overlay(widget.theme.ambientPlanet),
          ),
        ),
      ),
    ];
  }

  // -- Pareshan: layered drifting fog + dim light beams. --
  //
  // v4.3 — three fog banks slide CONTINUOUSLY in opposite
  // directions at different speeds (an infinite marquee of two
  // identical copies, so the drift never jumps or snaps back),
  // instead of the old small back-and-forth sway. Each bank's
  // edges are faded with a horizontal ShaderMask, so the mist
  // melts into the screen instead of ending in a hard strip.
  List<Widget> _pareshanLayers(double t, double w, double h) {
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
            opacity: 0.08 +
                0.06 *
                    (0.5 + 0.5 * math.sin(t * math.pi * 2 * 2)),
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
            opacity: 0.06 +
                0.05 *
                    (1.0 -
                        (0.5 +
                            0.5 * math.sin(t * math.pi * 2 * 2))),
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
      // Three fog banks, sliding continuously at different
      // speeds and in opposite directions.
      _fogMarquee(
        t: t,
        w: w,
        top: h * 0.06,
        height: h * 0.30,
        speed: 1.0,
        phase: 0.0,
        opacity: 0.50,
      ),
      _fogMarquee(
        t: t,
        w: w,
        top: h * 0.36,
        height: h * 0.36,
        speed: 1.7,
        phase: 0.4,
        opacity: 0.42,
        reverse: true,
      ),
      _fogMarquee(
        t: t,
        w: w,
        top: h * 0.64,
        height: h * 0.28,
        speed: 2.4,
        phase: 0.7,
        opacity: 0.35,
      ),
    ];
  }

  /// One fog bank sliding continuously across the screen.
  ///
  /// Two identical copies of the fog PNG sit side by side (3
  /// screen-widths total); the row slides by one copy-width per
  /// cycle and wraps, so the drift is seamless — the mist never
  /// snaps back. The fog PNG itself is horizontally tileable
  /// (its left/right edges were crossfaded in the image file),
  /// so the two copies meet with no visible seam. A horizontal
  /// ShaderMask fades the bank's left and right edges into the
  /// screen. [speed] is cycles per 60 s clock; [reverse] slides
  /// it the other way.
  Widget _fogMarquee({
    required double t,
    required double w,
    required double top,
    required double height,
    required double speed,
    required double phase,
    required double opacity,
    bool reverse = false,
  }) {
    final double progress = (t * speed + phase) % 1.0;
    final double shift = (reverse ? 1.0 - progress : progress) * w * 1.5;
    return Positioned(
      top: top,
      left: 0,
      right: 0,
      height: height,
      child: ShaderMask(
        shaderCallback: (Rect bounds) => const LinearGradient(
          begin: Alignment.centerLeft,
          end: Alignment.centerRight,
          colors: <Color>[
            Colors.transparent,
            Colors.white,
            Colors.white,
            Colors.transparent,
          ],
          stops: <double>[0.0, 0.18, 0.82, 1.0],
        ).createShader(bounds),
        blendMode: BlendMode.dstIn,
        child: Stack(
          children: <Widget>[
            Positioned(
              left: -shift,
              top: 0,
              width: w * 3.0,
              height: height,
              child: Opacity(
                opacity: opacity,
                child: Row(
                  children: <Widget>[
                    _overlay(
                      widget.theme.ambientOverlay,
                      width: w * 1.5,
                      height: height,
                      fit: BoxFit.cover,
                    ),
                    _overlay(
                      widget.theme.ambientOverlay,
                      width: w * 1.5,
                      height: height,
                      fit: BoxFit.cover,
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // -- Pur-Sukoon: sakura branch + drifting petals. --
  //
  // PERFECT as it is. Do not touch.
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

/// One falling / rising particle: a petal or an ember. [speed] is
/// cycles per 60 s clock (an ember ~8 = a 7 s climb; a petal ~5 =
/// a 12 s drift). [sway] is the horizontal wobble in pixels;
/// [rotSpeed] is rotations per clock.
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

/// One golden bokeh dust mote (Khush): a tiny glowing dot that
/// rises slowly through the sunlight with a gentle sway, fading
/// in and out as it climbs.
class _BokehSpec {
  factory _BokehSpec.random(math.Random rand) {
    return _BokehSpec(
      x: rand.nextDouble(),
      phase: rand.nextDouble(),
      speed: 2 + rand.nextDouble() * 1.5,
      size: 6 + rand.nextDouble() * 10,
      opacity: 0.25 + rand.nextDouble() * 0.35,
      sway: 10 + rand.nextDouble() * 14,
    );
  }

  const _BokehSpec({
    required this.x,
    required this.phase,
    required this.speed,
    required this.size,
    required this.opacity,
    required this.sway,
  });

  /// Horizontal start, 0..1 of the screen width.
  final double x;

  /// Start offset in the cycle, 0..1.
  final double phase;

  /// Rise cycles per 60 s clock (2–3.5 = a 17–30 s rise).
  final double speed;

  /// Display size in pixels.
  final double size;

  /// Peak opacity, 0..1.
  final double opacity;

  /// Horizontal wobble amplitude in pixels.
  final double sway;
}

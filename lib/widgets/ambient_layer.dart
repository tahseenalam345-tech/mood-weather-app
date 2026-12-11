import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter_animate/flutter_animate.dart';
import 'package:material_ui/material_ui.dart';

import '../models/mood.dart';
import '../theme/mood_theme.dart';
import 'cosmos_night.dart';

/// Ambient mood layer (v4.4) — the living sky behind the glass.
///
/// v4.2 replaced the flat 2D cartoon Lottie vectors with realistic
/// 3D transparent PNG overlays placed FULL-SCREEN edge-to-edge.
/// v4.3 blends them in properly, because the overlays still read
/// as static cut-outs with rough edges.
/// v4.4 rebuilds the Thaka Hua night as a real-time GPU cosmos:
///
/// * Khush — a photorealistic golden sunrise painting
///   (`assets/images/bg_khush.png`, 9:16, v4.13): slate-blue
///   dawn sky, golden-rimmed clouds, sun on the left horizon
///   with sunbeams, hazy mountains, golden valley mist and
///   sunlit green-gold meadow hills — no text, no orb, no
///   birds inside the image. It breathes with a slow zoom
///   (scale 1.03 → 1.08 over 12 s, infinite reverse). The
///   v4.9–v4.12.1 GPU sunrise shader is DELETED: its three
///   textured ridge masks rendered as three horizontal brown
///   cut lines and its V-line birds read as fake stick-birds.
///   Zero code-drawn hills, zero code-drawn birds remain.
/// * Udaas — a photorealistic dark storm valley painting
///   (`assets/images/bg_udaas.png`, 9:16, v4.13): billowing
///   silver-grey / charcoal storm clouds across the top 35%,
///   mist-shrouded mountains and dark evergreen pines, wet
///   dark-emerald mossy ground with a glistening winding
///   stream — no text, no orb, no birds inside the image.
///   Same slow breathing zoom as Khush, plus a subtle
///   animated rain overlay falling strictly below the clouds
///   (top: 200) and a soft lightning flash every 4–6 s (owned
///   by [LiveAtmosphereBackground], in sync with the thunder
///   clap). The v4.12–v4.12.1 GPU storm shader is DELETED,
///   so there is no bolt, no shader rain, no double rain.
///   The lightning reflects on the center blue-violet liquid
///   orb via the flash-boosted orb glow in [build], and the
///   thunder clap fires in sync (see
///   [LiveAtmosphereBackground.onLightningStrike]).
/// * Ghussa — a photorealistic volcanic storm-valley painting
///   (`assets/images/bg_ghussa.png`, 9:16, v4.13.1): turbulent
///   dark crimson/charcoal storm clouds lit from below by fiery
///   magma light, rugged obsidian cliffs with wind-blown smoke,
///   glowing molten lava cracks at the bottom — no text, no orb
///   inside the image. It breathes with an intense zoom + wind
///   sway (scale 1.03 → 1.09, moveX -8 → +8 over 8 s), plus a
///   subtle overlay of rising orange-gold embers and fast
///   diagonal wind gusts. The v4.5 GPU storm shader is DELETED,
///   so there is no flat brown/red shader sky. The fire glow
///   rises *behind* the solid frosted-glass bottom nav (see
///   [_BottomNav]), never over the icons.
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
  /// owned by [LiveAtmosphereBackground]. The orb glow reads
  /// this, so the orb brightens in perfect sync with the
  /// flash and the thunder clap. Null for every other mood
  /// (and in tests that pump this layer alone).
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
      case Mood.purSukoon:
        _falls = List<_FallSpec>.generate(
            10, (_) => _FallSpec.petal(rand));
      default:
        _falls = const <_FallSpec>[];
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
          // Udaas lightning reflects on the center blue-violet
          // liquid orb: the orb glow brightens in sync with the
          // storm flash (v4.13). The drift clock ticks every
          // frame, so the boost updates live without a second
          // AnimatedBuilder.
          final double flashBoost =
              widget.mood == Mood.udaas && widget.lightningFlash != null
                  ? widget.lightningFlash!.value * 0.45
                  : 0.0;
          return Stack(
            children: <Widget>[
              // Soft radial glow behind the orb — the lens flare
              // for Khush, the ember glow for Ghussa (low, warm),
              // the mist glow for the others.
              _orbGlow(w, h, opacityBoost: flashBoost),
              ..._moodLayers(t, w, h),
            ],
          );
        },
      ),
    );
  }

  Widget _orbGlow(double w, double h, {double opacityBoost = 0.0}) {
    final double glowSize = (w * 0.86).clamp(240.0, 360.0);
    return _radialGlow(
      color: widget.theme.orbGlow,
      size: glowSize,
      opacity: (0.38 + opacityBoost).clamp(0.0, 0.85),
      top: 24.0,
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

  // -- Khush: photorealistic golden sunrise artwork (v4.13). --
  //
  // The v4.9–v4.12.1 GPU sunrise shader is DELETED — its three
  // textured ridge masks rendered as three horizontal brown cut
  // lines and its V-line birds read as fake stick-birds. The
  // sky is now a generated photorealistic painting
  // (`assets/images/bg_khush.png`, 9:16, no text, no orb, no
  // birds inside the image): slate-blue dawn sky, golden-rimmed
  // clouds, sun on the left horizon with sunbeams, hazy
  // mountains, golden valley mist, sunlit green-gold meadow
  // hills. It breathes with a slow zoom (scale 1.03 → 1.08
  // over 12 s, infinite reverse). If the PNG is missing the
  // mesh gradient underneath still shows — never a crash,
  // never a black screen.
  List<Widget> _khushLayers(double t, double w, double h) {
    return <Widget>[
      _breathingBackground('assets/images/bg_khush.png', 'khush_sunrise'),
    ];
  }

  // -- Udaas: photorealistic dark storm valley artwork (v4.13). --
  //
  // The v4.12–v4.12.1 GPU storm shader is DELETED. The scene
  // is now a generated photorealistic painting
  // (`assets/images/bg_udaas.png`, 9:16, no text, no orb, no
  // birds inside the image): billowing silver-grey / charcoal
  // storm clouds across the top 35%, mist-shrouded mountains
  // and dark evergreen pines, wet dark-emerald mossy ground
  // with a glistening winding stream. It breathes with the
  // same slow zoom as Khush. A subtle animated rain overlay
  // falls strictly below the clouds (top: 200), and the soft
  // lightning flash (owned by [LiveAtmosphereBackground],
  // synced with the thunder clap) still brightens the orb
  // glow through [lightningFlash].
  List<Widget> _udaasLayers(double t, double w, double h) {
    return <Widget>[
      _breathingBackground('assets/images/bg_udaas.png', 'udaas_storm'),
      _rainOverlay(t),
    ];
  }

  /// Full-screen generated artwork with a slow breathing zoom
  /// (v4.13) — scale 1.03 → 1.08 over 12 s, easeInOut,
  /// infinite reverse. The image IS the whole scene now: no
  /// shader, no code-drawn hills, no code-drawn birds. If the
  /// PNG is missing (fresh pull before the delivered artwork
  /// is placed) the errorBuilder renders nothing and the mesh
  /// gradient underneath still shows — never a crash, never a
  /// black screen. The scale never drops below 1.03, so the
  /// cover-fit image always overhangs the screen edges and no
  /// gap can appear while it breathes.
  ///
  /// Ghussa (v4.13.1) breathes harder: scale 1.03 → 1.09 with
  /// a horizontal wind sway (moveX -8 → +8) over 8 s.
  Widget _breathingBackground(
    String asset,
    String key, {
    double scaleEnd = 1.08,
    int durationMs = 12000,
    double moveX = 0.0,
  }) {
    final Widget image = Image.asset(
      asset,
      fit: BoxFit.cover,
      errorBuilder: (context, error, stackTrace) =>
          const SizedBox.shrink(),
    );
    // NOTE: no `Widget` type annotation here — the inferred
    // type is `Animate`, and the flutter_animate effect
    // extensions (scale/moveX) live on `AnimateManager`, so
    // annotating as `Widget` would hide `.moveX()`.
    final animated = image
        .animate(onPlay: (controller) => controller.repeat(reverse: true))
        .scale(
          begin: const Offset(1.03, 1.03),
          end: Offset(scaleEnd, scaleEnd),
          duration: durationMs.ms,
          curve: Curves.easeInOut,
        );
    final Widget swayed = moveX == 0.0
        ? animated
        : animated.moveX(
            begin: -moveX,
            end: moveX,
            duration: durationMs.ms,
            curve: Curves.easeInOut,
          );
    return Positioned.fill(
      key: ValueKey<String>(key),
      child: swayed,
    );
  }

  /// Subtle animated rain (v4.13) — thin diagonal streaks
  /// falling below the cloud band only (top: 200, so rain
  /// never overlaps the clouds in the artwork). Driven by the
  /// layer's 60 s drift clock. Streaks only: no mountains, no
  /// birds, nothing else code-drawn.
  Widget _rainOverlay(double t) {
    return Positioned(
      top: 200.0,
      left: 0,
      right: 0,
      bottom: 0,
      child: ClipRect(
        child: CustomPaint(
          painter: _RainPainter(t: t),
        ),
      ),
    );
  }

  // -- Ghussa: photorealistic volcanic storm-valley artwork
  // (v4.13.1). --
  //
  // The v4.5 GPU volcanic storm shader is DELETED — its flat
  // brown/red sky is gone. The scene is now a generated
  // photorealistic painting (`assets/images/bg_ghussa.png`,
  // 9:16, no text, no orb inside the image): turbulent dark
  // crimson/charcoal storm clouds lit from below by fiery
  // magma light, rugged obsidian cliffs with wind-blown smoke,
  // glowing molten lava cracks at the bottom. It breathes
  // with an intense zoom + wind sway (scale 1.03 → 1.09,
  // moveX -8 → +8 over 8 s, infinite reverse), plus a subtle
  // overlay of rising orange-gold embers and fast diagonal
  // wind gusts (a lightweight particle painter — embers and
  // streaks only, no mountains, no flames, no birds). The
  // fire glow rises *behind* the solid frosted-glass bottom
  // nav bar, never over the icons.
  List<Widget> _ghussaLayers(double t, double w, double h) {
    return <Widget>[
      // 1. The generated artwork, full-screen, breathing with
      // an intense zoom + wind sway. If the PNG is missing
      // the dark crimson mesh gradient underneath still shows
      // — never a crash, never a black screen.
      _breathingBackground(
        'assets/images/bg_ghussa.png',
        'ghussa_artwork',
        scaleEnd: 1.09,
        durationMs: 8000,
        moveX: 8.0,
      ),
      // 2. Rising embers + fast wind gusts, behind the center
      // red liquid orb and the UI cards (this whole layer is
      // the background — the orb and cards sit above it).
      Positioned.fill(
        child: CustomPaint(
          painter: _EmberPainter(t: t),
        ),
      ),
    ];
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

/// One falling particle: a petal. [speed] is cycles per 60 s
/// clock (a petal ~5 = a 12 s drift). [sway] is the horizontal
/// wobble in pixels; [rotSpeed] is rotations per clock.
///
/// (v4.5 — the ember factory is gone: Ghussa's embers are
/// procedural inside the storm shader now.)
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

/// One rain streak (v4.13): a thin diagonal line falling
/// below the Udaas cloud band. [speed] is cycles per 60 s
/// clock — a near streak at ~65 falls once every ~0.9 s,
/// a far one at ~40 once every ~1.5 s.
class _RainStreak {
  const _RainStreak({
    required this.x,
    required this.phase,
    required this.speed,
    required this.length,
    required this.alpha,
    required this.width,
  });

  /// Horizontal start, 0..1 of the width.
  final double x;

  /// Start offset in the cycle, 0..1.
  final double phase;

  /// Cycles per 60 s clock.
  final double speed;

  /// Streak length in pixels.
  final double length;

  /// Streak opacity, 0..1.
  final double alpha;

  /// Streak width in pixels.
  final double width;
}

/// Thin falling rain streaks (v4.13) — the only code-drawn
/// element on the Udaas scene: no mountains, no birds, no
/// clouds. Two depths (fast crisp foreground, slow faint
/// background mist rain) with a slight wind slant. Subtle
/// by design: low alpha, short streaks.
class _RainPainter extends CustomPainter {
  _RainPainter({required this.t});

  /// 0..1 of the 60 s drift clock.
  final double t;

  static final List<_RainStreak> _streaks = _buildStreaks();

  static List<_RainStreak> _buildStreaks() {
    final math.Random rand = math.Random(413);
    return List<_RainStreak>.generate(36, (int i) {
      final bool near = i % 3 != 0;
      return _RainStreak(
        x: rand.nextDouble(),
        phase: rand.nextDouble(),
        speed: near
            ? 62.0 + rand.nextDouble() * 8.0
            : 36.0 + rand.nextDouble() * 6.0,
        length: near
            ? 16.0 + rand.nextDouble() * 10.0
            : 9.0 + rand.nextDouble() * 6.0,
        alpha: near ? 0.22 : 0.12,
        width: near ? 1.4 : 1.0,
      );
    });
  }

  @override
  void paint(Canvas canvas, Size size) {
    // Gentle wind drift across one fall, in pixels.
    final double slant = size.width * 0.02;
    for (final _RainStreak s in _streaks) {
      final double p = (t * s.speed + s.phase) % 1.0;
      final double y = p * (size.height + s.length) - s.length;
      final double x = s.x * size.width - p * slant;
      final Paint paint = Paint()
        ..color = const Color(0xFFDCE8FF).withValues(alpha: s.alpha)
        ..strokeWidth = s.width
        ..strokeCap = StrokeCap.round;
      canvas.drawLine(
        Offset(x, y),
        Offset(x - slant * 0.12, y + s.length),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _RainPainter oldDelegate) =>
      t != oldDelegate.t;
}

/// One rising fire ember (v4.13.1): a glowing orange-gold
/// dot rising from the lava-lit bottom toward the storm
/// clouds. [speed] is cycles per 60 s clock — an ember at
/// ~10 rises once every ~6 s.
class _Ember {
  const _Ember({
    required this.x,
    required this.phase,
    required this.speed,
    required this.size,
    required this.alpha,
    required this.sway,
  });

  /// Horizontal start, 0..1 of the width.
  final double x;

  /// Start offset in the cycle, 0..1.
  final double phase;

  /// Cycles per 60 s clock.
  final double speed;

  /// Core radius in pixels.
  final double size;

  /// Peak opacity, 0..1.
  final double alpha;

  /// Horizontal wobble in pixels.
  final double sway;
}

/// One fast wind gust (v4.13.1): a long translucent
/// diagonal streak sweeping rapidly across the screen.
class _WindGust {
  const _WindGust({
    required this.y,
    required this.phase,
    required this.speed,
    required this.length,
    required this.alpha,
  });

  /// Vertical position, 0..1 of the height.
  final double y;

  /// Start offset in the cycle, 0..1.
  final double phase;

  /// Cycles per 60 s clock — a gust at ~7 crosses the
  /// screen in ~8 s.
  final double speed;

  /// Streak length in pixels.
  final double length;

  /// Streak opacity, 0..1.
  final double alpha;
}

/// Rising fire embers + fast wind gusts (v4.13.1) — the
/// only code-drawn elements on the Ghussa scene: glowing
/// dots rising and diagonal translucent streaks sweeping.
/// No mountains, no flames, no birds. Subtle by design:
/// low alpha, small embers, so the volcanic artwork stays
/// the star and the UI text stays crisp.
class _EmberPainter extends CustomPainter {
  _EmberPainter({required this.t});

  /// 0..1 of the 60 s drift clock.
  final double t;

  static final List<_Ember> _embers = _buildEmbers();
  static final List<_WindGust> _gusts = _buildGusts();

  static List<_Ember> _buildEmbers() {
    final math.Random rand = math.Random(4131);
    return List<_Ember>.generate(22, (_) {
      return _Ember(
        x: rand.nextDouble(),
        phase: rand.nextDouble(),
        speed: 8.0 + rand.nextDouble() * 6.0,
        size: 1.4 + rand.nextDouble() * 1.6,
        alpha: 0.45 + rand.nextDouble() * 0.4,
        sway: 8.0 + rand.nextDouble() * 18.0,
      );
    });
  }

  static List<_WindGust> _buildGusts() {
    final math.Random rand = math.Random(4132);
    return List<_WindGust>.generate(7, (_) {
      return _WindGust(
        y: 0.08 + rand.nextDouble() * 0.8,
        phase: rand.nextDouble(),
        speed: 5.0 + rand.nextDouble() * 3.0,
        length: 120.0 + rand.nextDouble() * 110.0,
        alpha: 0.05 + rand.nextDouble() * 0.07,
      );
    });
  }

  @override
  void paint(Canvas canvas, Size size) {
    // Rising embers: born at the lava-lit bottom, rising to
    // the clouds with a gentle sideways wobble and a hot
    // flicker. Each ember is a bright core + a soft halo.
    for (final _Ember e in _embers) {
      final double p = (t * e.speed + e.phase) % 1.0;
      // Fade in at birth, fade out near the top.
      final double life = (p / 0.12).clamp(0.0, 1.0) *
          ((1.0 - p) / 0.15).clamp(0.0, 1.0);
      // Hot flicker: 3 flickers per rise.
      final double flicker =
          0.65 + 0.35 * math.sin((t * e.speed + e.phase) * math.pi * 2 * 3);
      final double alpha = e.alpha * life * flicker;
      if (alpha <= 0.02) continue;
      final double y = (1.0 - p) * (size.height + 20) - 10;
      final double x = e.x * size.width +
          math.sin((t * 2.0 + e.phase) * math.pi * 2) * e.sway;
      // Soft halo.
      canvas.drawCircle(
        Offset(x, y),
        e.size * 3.2,
        Paint()
          ..color = const Color(0xFFFF8A3D).withValues(alpha: alpha * 0.22),
      );
      // Bright core.
      canvas.drawCircle(
        Offset(x, y),
        e.size,
        Paint()
          ..color = const Color(0xFFFFC46B).withValues(alpha: alpha),
      );
    }
    // Fast diagonal wind gusts sweeping across the screen.
    for (final _WindGust g in _gusts) {
      final double p = (t * g.speed + g.phase) % 1.0;
      final double x =
          (p * 1.3 - 0.15) * size.width;
      final double y = g.y * size.height;
      // Slight diagonal slope: the streak falls a little as
      // it sweeps, like wind-driven smoke.
      final double slope = g.length * 0.12;
      canvas.drawLine(
        Offset(x, y),
        Offset(x + g.length, y + slope),
        Paint()
          ..color = const Color(0xFFFFD9A0).withValues(alpha: g.alpha)
          ..strokeWidth = 1.6
          ..strokeCap = StrokeCap.round,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _EmberPainter oldDelegate) =>
      t != oldDelegate.t;
}

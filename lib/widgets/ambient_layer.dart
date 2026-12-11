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
/// * Ghussa — a photorealistic ERUPTING VOLCANO painting
///   (`assets/images/bg_ghussa.png`, 9:16, v4.13.2): a towering
///   dark volcanic peak in the center-background erupting with
///   bright molten orange-gold lava bursting from its crater,
///   glowing lava rivers flowing down the rocky slopes, thick
///   billowing ash smoke and steam, under turbulent dark
///   charcoal/crimson storm clouds — no text, no orb inside
///   the image. It breathes with an intense zoom + wind sway
///   (scale 1.03 → 1.09, moveX -8 → +8 over 8 s), plus a live
///   55 s volcano cycle: flickering teardrop flame tongues +
///   sharp streak sparks (BlendMode.plus, #FFF3B0 → #FF6B00
///   → #D92600 — NO round circles, the v4.13.1 bubble embers
///   are deleted), an additive flowing-lava shimmer along the
///   crater + rivers, and 2–3 soft smoke/steam wisps rising
///   from the lava streams. The v4.5 GPU storm shader is
///   DELETED, so there is no flat brown/red shader sky. The
///   fire glow rises *behind* the solid frosted-glass bottom
///   nav (see [_BottomNav]), never over the icons.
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
    with TickerProviderStateMixin {
  /// One slow clock (60 s per cycle) for every drift, fall,
  /// twinkle and pulse in the layer. Particle speeds are
  /// expressed as cycles per clock, so a rain streak at speed 50
  /// falls once every 1.2 s while a petal at speed 5 takes 12 s
  /// to cross the screen. A single controller (no Timers) means
  /// nothing is left pending when the widget is disposed.
  late final AnimationController _drift;

  /// The 55 s volcano cycle (v4.13.2) — one slow seamless loop
  /// for the Ghussa flowing-lava shimmer + rising smoke/steam
  /// wisps. Kept separate from the 60 s drift clock so the two
  /// loops never sync up and the scene never repeats visibly.
  late final AnimationController _volcano;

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
    _volcano = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 55),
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
    _volcano.dispose();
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

  // -- Ghussa: photorealistic ERUPTING VOLCANO artwork
  // (v4.13.2). --
  //
  // The v4.5 GPU volcanic storm shader is DELETED — its flat
  // brown/red sky is gone. The scene is now a generated
  // photorealistic painting (`assets/images/bg_ghussa.png`,
  // 9:16, no text, no orb inside the image): a towering dark
  // volcanic peak in the center-background erupting with
  // bright molten orange-gold lava bursting from its crater,
  // glowing lava rivers flowing down the rocky slopes, thick
  // billowing ash smoke and steam. It breathes with an intense
  // zoom + wind sway (scale 1.03 → 1.09, moveX -8 → +8 over
  // 8 s, infinite reverse), plus a live 55 s volcano cycle:
  // an additive flowing-lava shimmer along the crater +
  // rivers, 2–3 soft smoke/steam wisps rising from the lava
  // streams, and flickering teardrop flame tongues + sharp
  // streak sparks (BlendMode.plus — NO round circles, the
  // v4.13.1 bubble embers are deleted) with fast diagonal
  // wind gusts. Everything sits behind the center red liquid
  // orb and the UI cards, and the fire glow rises *behind*
  // the solid frosted-glass bottom nav bar, never over the
  // icons.
  List<Widget> _ghussaLayers(double t, double w, double h) {
    // The 55 s volcano cycle drives the lava shimmer and the
    // rising smoke; the 60 s drift clock drives the flames
    // and sparks. Both are read inside the drift
    // AnimatedBuilder, which ticks every frame, so both stay
    // live without a second AnimatedBuilder.
    final double v = _volcano.value;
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
      // 2. Flowing lava shimmer — an additive warm orange-gold
      // emissive pulse along the crater + lava rivers, with a
      // bright band flowing downward, so the molten lava
      // visibly glows and moves.
      Positioned.fill(
        child: CustomPaint(
          painter: _LavaShimmerPainter(v: v),
        ),
      ),
      // 3. Rising volcanic steam / smoke (Bhaap / Dhua) — 3
      // soft semi-transparent wisps drifting up from the hot
      // lava streams at the bottom, dissolving as they rise
      // (vertical ShaderMask fade).
      Positioned.fill(
        child: ShaderMask(
          shaderCallback: (Rect bounds) => const LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: <Color>[
              Color(0x00FFFFFF),
              Color(0xFFFFFFFF),
            ],
            stops: <double>[0.0, 0.55],
          ).createShader(bounds),
          blendMode: BlendMode.dstIn,
          child: CustomPaint(
            painter: _SmokeWispPainter(v: v),
          ),
        ),
      ),
      // 4. Flickering flame tongues + sharp streak sparks +
      // fast wind gusts, behind the center red liquid orb and
      // the UI cards (this whole layer is the background — the
      // orb and cards sit above it).
      Positioned.fill(
        child: CustomPaint(
          painter: _VolcanoPainter(t: t),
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

/// One flickering flame tongue (v4.13.2): an organic
/// teardrop of fire — wide base, pointed tip, slight
/// S-curve sway — rising from the lava-lit bottom edge or
/// the volcano slopes. [speed] is cycles per 60 s clock.
class _FlameTongue {
  const _FlameTongue({
    required this.x,
    required this.baseY,
    required this.phase,
    required this.speed,
    required this.height,
    required this.width,
    required this.alpha,
  });

  /// Horizontal center, 0..1 of the width.
  final double x;

  /// Base height, 0..1 of the height (1.0 = bottom edge).
  final double baseY;

  /// Start offset in the cycle, 0..1.
  final double phase;

  /// Cycles per 60 s clock.
  final double speed;

  /// Tongue height in pixels.
  final double height;

  /// Tongue width in pixels.
  final double width;

  /// Peak opacity, 0..1.
  final double alpha;
}

/// One sharp spark streak (v4.13.2): a thin glowing streak
/// stretched along its velocity vector, rising fast from
/// the lava with a slight diagonal drift.
class _SparkStreak {
  const _SparkStreak({
    required this.x,
    required this.phase,
    required this.speed,
    required this.length,
    required this.alpha,
    required this.drift,
  });

  /// Horizontal start, 0..1 of the width.
  final double x;

  /// Start offset in the cycle, 0..1.
  final double phase;

  /// Cycles per 60 s clock — a spark at ~14 crosses the
  /// screen in ~4 s.
  final double speed;

  /// Streak length in pixels.
  final double length;

  /// Peak opacity, 0..1.
  final double alpha;

  /// Horizontal drift in pixels over the rise.
  final double drift;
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

/// One lava river for the flowing-lava shimmer (v4.13.2):
/// a vertical band of additive warm glow running from the
/// crater down the volcano slopes.
class _LavaRiver {
  const _LavaRiver({
    required this.x,
    required this.yTop,
    required this.yBottom,
    required this.width,
    required this.phase,
  });

  /// Horizontal center, 0..1 of the width.
  final double x;

  /// Top of the river, 0..1 of the height (near the crater).
  final double yTop;

  /// Bottom of the river, 0..1 of the height.
  final double yBottom;

  /// River width in pixels.
  final double width;

  /// Start offset in the 55 s volcano cycle, 0..1.
  final double phase;
}

/// One rising smoke/steam wisp (v4.13.2): a soft chain of
/// mist blobs drifting up from the hot lava streams.
class _SmokeWisp {
  const _SmokeWisp({
    required this.x,
    required this.speed,
    required this.phase,
  });

  /// Horizontal center, 0..1 of the width.
  final double x;

  /// Cycles per 55 s volcano cycle.
  final double speed;

  /// Start offset in the cycle, 0..1.
  final double phase;
}

/// Flickering flame tongues + sharp streak sparks + fast
/// wind gusts (v4.13.2) — the only code-drawn fire on the
/// Ghussa scene. The v4.13.1 round dot/bubble embers are
/// GONE (they read as fake soap bubbles): flames are now
/// organic teardrop tongues with a glowing core (#FFF3B0 →
/// #FF6B00 → #D92600, BlendMode.plus) and the sparks are
/// thin streaks stretched along their motion. No mountains,
/// no round circles, no birds. The artwork stays the star
/// and the UI text stays crisp.
class _VolcanoPainter extends CustomPainter {
  _VolcanoPainter({required this.t});

  /// 0..1 of the 60 s drift clock.
  final double t;

  static final List<_FlameTongue> _flames = _buildFlames();
  static final List<_SparkStreak> _sparks = _buildSparks();
  static final List<_WindGust> _gusts = _buildGusts();

  static List<_FlameTongue> _buildFlames() {
    final math.Random rand = math.Random(4132);
    // 5 tongues along the bottom edge (the lava streams)
    // and 5 up the volcano slopes (center band).
    return List<_FlameTongue>.generate(10, (int i) {
      return _FlameTongue(
        x: i < 5
            ? 0.08 + rand.nextDouble() * 0.84
            : 0.32 + rand.nextDouble() * 0.36,
        baseY: i < 5
            ? 0.94 + rand.nextDouble() * 0.06
            : 0.55 + rand.nextDouble() * 0.35,
        phase: rand.nextDouble(),
        speed: 6.0 + rand.nextDouble() * 6.0,
        height: 34.0 + rand.nextDouble() * 56.0,
        width: 9.0 + rand.nextDouble() * 9.0,
        alpha: 0.5 + rand.nextDouble() * 0.4,
      );
    });
  }

  static List<_SparkStreak> _buildSparks() {
    final math.Random rand = math.Random(4133);
    return List<_SparkStreak>.generate(14, (_) {
      return _SparkStreak(
        x: 0.05 + rand.nextDouble() * 0.9,
        phase: rand.nextDouble(),
        speed: 10.0 + rand.nextDouble() * 8.0,
        length: 12.0 + rand.nextDouble() * 18.0,
        alpha: 0.5 + rand.nextDouble() * 0.45,
        drift: -30.0 + rand.nextDouble() * 60.0,
      );
    });
  }

  static List<_WindGust> _buildGusts() {
    final math.Random rand = math.Random(4134);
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
    // Flame tongues: teardrop paths (wide base, pointed
    // tip, S-curve sway) with a turbulent sinusoidal
    // flicker — the height breathes 3–5 times per rise.
    // Outer tongue #FF6B00 over deep #D92600, inner core
    // #FFF3B0, all additive (BlendMode.plus).
    for (final _FlameTongue f in _flames) {
      final double cycle = (t * f.speed + f.phase) % 1.0;
      // Fade in at birth, fade out at the top.
      final double life = (cycle / 0.15).clamp(0.0, 1.0) *
          ((1.0 - cycle) / 0.2).clamp(0.0, 1.0);
      // Turbulent flicker: two sines beating against each other.
      final double flicker = 0.72 +
          0.18 * math.sin((t * f.speed + f.phase) * math.pi * 2 * 3) +
          0.10 * math.sin((t * f.speed + f.phase) * math.pi * 2 * 5 + 1.3);
      final double alpha = f.alpha * life * flicker;
      if (alpha <= 0.02) continue;
      final double baseY = f.baseY * size.height;
      // The tongue rises a little as it burns, then fades.
      final double rise = cycle * 26.0;
      final double y0 = baseY - rise;
      final double h = f.height * flicker;
      final double cx = f.x * size.width;
      // Tip sways side to side — the S-curve.
      final double tipX =
          cx + math.sin((t * f.speed + f.phase) * math.pi * 2 * 2) * 7.0;
      final double w = f.width;
      final Path outer = Path()
        ..moveTo(cx - w / 2, y0)
        ..quadraticBezierTo(cx - w * 0.62, y0 - h * 0.55, tipX, y0 - h)
        ..quadraticBezierTo(cx + w * 0.62, y0 - h * 0.55, cx + w / 2, y0)
        ..quadraticBezierTo(cx, y0 + h * 0.12, cx - w / 2, y0)
        ..close();
      canvas.drawPath(
        outer,
        Paint()
          ..color = const Color(0xFFD92600).withValues(alpha: alpha * 0.55)
          ..blendMode = BlendMode.plus,
      );
      final Path inner = Path()
        ..moveTo(cx - w * 0.26, y0)
        ..quadraticBezierTo(cx - w * 0.34, y0 - h * 0.5, tipX, y0 - h * 0.82)
        ..quadraticBezierTo(cx + w * 0.34, y0 - h * 0.5, cx + w * 0.26, y0)
        ..quadraticBezierTo(cx, y0 + h * 0.08, cx - w * 0.26, y0)
        ..close();
      canvas.drawPath(
        inner,
        Paint()
          ..color = const Color(0xFFFFF3B0).withValues(alpha: alpha)
          ..blendMode = BlendMode.plus,
      );
    }
    // Sharp streak sparks: thin lines stretched along the
    // rise direction, bright #FFF3B0 core + #FF6B00 halo.
    for (final _SparkStreak s in _sparks) {
      final double p = (t * s.speed + s.phase) % 1.0;
      final double life = (p / 0.1).clamp(0.0, 1.0) *
          ((1.0 - p) / 0.2).clamp(0.0, 1.0);
      final double alpha = s.alpha * life;
      if (alpha <= 0.02) continue;
      final double y = (1.0 - p) * (size.height + 30) - 15;
      final double x = s.x * size.width + p * s.drift;
      // Slight diagonal: the streak leans along its drift.
      final double dx = s.drift * 0.06;
      final Offset head = Offset(x, y);
      final Offset tail = Offset(x - dx, y + s.length);
      canvas.drawLine(
        tail,
        head,
        Paint()
          ..color = const Color(0xFFFF6B00).withValues(alpha: alpha * 0.6)
          ..strokeWidth = 2.4
          ..strokeCap = StrokeCap.round
          ..blendMode = BlendMode.plus,
      );
      canvas.drawLine(
        tail,
        head,
        Paint()
          ..color = const Color(0xFFFFF3B0).withValues(alpha: alpha)
          ..strokeWidth = 1.1
          ..strokeCap = StrokeCap.round
          ..blendMode = BlendMode.plus,
      );
    }
    // Fast diagonal wind gusts sweeping across the screen
    // (unchanged from v4.13.1).
    for (final _WindGust g in _gusts) {
      final double p = (t * g.speed + g.phase) % 1.0;
      final double x = (p * 1.3 - 0.15) * size.width;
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
  bool shouldRepaint(covariant _VolcanoPainter oldDelegate) =>
      t != oldDelegate.t;
}

/// Flowing lava shimmer (v4.13.2): an additive warm
/// orange-gold glow pulsing along the volcano crater and
/// the lava rivers, with a bright band flowing downward —
/// so the molten lava visibly glows and moves. Driven by
/// the 55 s volcano cycle [v]. BlendMode.screen, low
/// alpha: a shimmer over the artwork, never a wash.
class _LavaShimmerPainter extends CustomPainter {
  _LavaShimmerPainter({required this.v});

  /// 0..1 of the 55 s volcano cycle.
  final double v;

  /// Lava rivers: center x, top y (near the crater),
  /// bottom y, width, phase — all in 0..1 except width.
  static const List<_LavaRiver> _rivers = <_LavaRiver>[
    _LavaRiver(x: 0.47, yTop: 0.30, yBottom: 0.96, width: 22.0, phase: 0.0),
    _LavaRiver(x: 0.55, yTop: 0.34, yBottom: 0.90, width: 16.0, phase: 0.33),
    _LavaRiver(x: 0.62, yTop: 0.38, yBottom: 0.82, width: 13.0, phase: 0.66),
    _LavaRiver(x: 0.40, yTop: 0.42, yBottom: 0.78, width: 11.0, phase: 0.5),
    _LavaRiver(x: 0.70, yTop: 0.46, yBottom: 0.72, width: 9.0, phase: 0.2),
  ];

  @override
  void paint(Canvas canvas, Size size) {
    for (final _LavaRiver r in _rivers) {
      final double top = r.yTop * size.height;
      final double bottom = r.yBottom * size.height;
      final double cx = r.x * size.width;
      // Slow emissive pulse: the whole river breathes.
      final double pulse =
          0.55 + 0.45 * math.sin((v + r.phase) * math.pi * 2);
      final double baseAlpha = 0.10 + 0.10 * pulse;
      final Rect rect =
          Rect.fromLTWH(cx - r.width / 2, top, r.width, bottom - top);
      canvas.drawRect(
        rect,
        Paint()
          ..shader = ui.Gradient.linear(
            Offset(cx, top),
            Offset(cx, bottom),
            <Color>[
              const Color(0xFFFFC46B).withValues(alpha: baseAlpha * 1.4),
              const Color(0xFFFF8A3D).withValues(alpha: baseAlpha),
              const Color(0xFFFF6B00).withValues(alpha: baseAlpha * 0.8),
            ],
            <double>[0.0, 0.5, 1.0],
          )
          ..blendMode = BlendMode.screen,
      );
      // Bright band flowing downward along the river.
      final double bandP = (v + r.phase) % 1.0;
      final double bandY = top + (bottom - top) * bandP;
      final double bandH = (bottom - top) * 0.16;
      final Rect band = Rect.fromLTWH(
        cx - r.width * 0.7,
        bandY - bandH / 2,
        r.width * 1.4,
        bandH,
      );
      canvas.drawRect(
        band,
        Paint()
          ..shader = ui.Gradient.linear(
            Offset(cx, band.top),
            Offset(cx, band.bottom),
            <Color>[
              const Color(0xFFFFF3B0).withValues(alpha: 0.0),
              const Color(0xFFFFF3B0)
                  .withValues(alpha: 0.30 * pulse + 0.10),
              const Color(0xFFFFF3B0).withValues(alpha: 0.0),
            ],
            <double>[0.0, 0.5, 1.0],
          )
          ..blendMode = BlendMode.screen,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _LavaShimmerPainter oldDelegate) =>
      v != oldDelegate.v;
}

/// Rising volcanic steam & smoke (v4.13.2): 3 soft
/// semi-transparent wisps drifting up from the hot lava
/// streams at the bottom. Each wisp is a chain of soft
/// radial-gradient mist blobs (cheap fbm-free mist) that
/// grows and dissolves as it rises. Driven by the 55 s
/// volcano cycle [v]; the layer is wrapped in a vertical
/// ShaderMask fade (see [_ghussaLayers]) so the wisps
/// dissolve as they climb. No PNGs — the image tool
/// cannot output transparency reliably.
class _SmokeWispPainter extends CustomPainter {
  _SmokeWispPainter({required this.v});

  /// 0..1 of the 55 s volcano cycle.
  final double v;

  static const List<_SmokeWisp> _wisps = <_SmokeWisp>[
    _SmokeWisp(x: 0.30, speed: 0.9, phase: 0.0),
    _SmokeWisp(x: 0.52, speed: 1.0, phase: 0.4),
    _SmokeWisp(x: 0.72, speed: 0.8, phase: 0.7),
  ];

  @override
  void paint(Canvas canvas, Size size) {
    for (final _SmokeWisp w in _wisps) {
      // 6 blobs per wisp, staggered along the rise.
      for (int i = 0; i < 6; i++) {
        final double q = (v * w.speed + w.phase + i * 0.13) % 1.0;
        // Fade in at birth, fade out near the top.
        final double life = math.sin(q * math.pi);
        if (life <= 0.02) continue;
        final double y = size.height * (0.98 - q * 0.72);
        final double wobble =
            math.sin((q * 3.0 + w.phase) * math.pi * 2) *
                size.width * 0.03;
        final double cx = w.x * size.width + wobble;
        final double r = 18.0 + q * 52.0;
        canvas.drawCircle(
          Offset(cx, y),
          r,
          Paint()
            ..shader = ui.Gradient.radial(
              Offset(cx, y),
              r,
              <Color>[
                const Color(0xFFC9C9D4).withValues(alpha: 0.10 * life),
                const Color(0xFFC9C9D4).withValues(alpha: 0.0),
              ],
              <double>[0.0, 1.0],
            ),
        );
      }
    }
  }

  @override
  bool shouldRepaint(covariant _SmokeWispPainter oldDelegate) =>
      v != oldDelegate.v;
}

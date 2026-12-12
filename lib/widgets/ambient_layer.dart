import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter_animate/flutter_animate.dart';
import 'package:material_ui/material_ui.dart';

import '../models/mood.dart';
import '../theme/mood_theme.dart';

/// v1.9.1 perf — cached soft-glow paints for every ambient
/// painter. Before, each particle allocated a fresh Paint + a
/// fresh radial-gradient shader on EVERY frame (rain 36, stars
/// 36, fog 20, motes 14, smoke 18...). Now a unit radial
/// gradient (center 0, radius 1) is cached per colour + alpha
/// bucket (1/32 steps — visually identical) and each glow is
/// drawn by translating/scaling the canvas, so paint() performs
/// zero Paint/shader allocations.
final Map<int, Paint> _glowPaintCache = <int, Paint>{};

Paint _glowPaint(Color color, double alpha, {bool threeStop = false}) {
  final int bucket = (alpha * 32).round().clamp(0, 32);
  final int key =
      (color.toARGB32() << 7) | (bucket << 1) | (threeStop ? 1 : 0);
  return _glowPaintCache.putIfAbsent(key, () {
    final double a = bucket / 32;
    return Paint()
      ..shader = ui.Gradient.radial(
        Offset.zero,
        1,
        threeStop
            ? <Color>[
                color.withValues(alpha: a),
                color.withValues(alpha: a * 0.35),
                color.withValues(alpha: 0.0),
              ]
            : <Color>[
                color.withValues(alpha: a),
                color.withValues(alpha: 0.0),
              ],
        threeStop
            ? const <double>[0.0, 0.55, 1.0]
            : const <double>[0.0, 1.0],
      )
      ..blendMode = BlendMode.screen;
  });
}

/// Draws one soft radial glow (BlendMode.screen) with a cached
/// paint — no per-frame allocation (v1.9.1).
void _drawGlow(
  Canvas canvas,
  Offset center,
  double radius,
  Color color,
  double alpha, {
  bool threeStop = false,
}) {
  if (radius <= 0 || alpha <= 0) return;
  canvas.save();
  canvas.translate(center.dx, center.dy);
  canvas.scale(radius);
  canvas.drawCircle(
      Offset.zero, 1, _glowPaint(color, alpha, threeStop: threeStop));
  canvas.restore();
}

/// v1.9.1 perf — ShaderMask whose fade shader is created once
/// per bounds and cached, instead of a fresh createShader() on
/// every repaint of the animated child underneath.
class _CachedFadeMask extends StatefulWidget {
  const _CachedFadeMask({required this.gradient, required this.child});

  final LinearGradient gradient;
  final Widget child;

  @override
  State<_CachedFadeMask> createState() => _CachedFadeMaskState();
}

class _CachedFadeMaskState extends State<_CachedFadeMask> {
  Rect? _bounds;
  Shader? _shader;

  Shader _callback(Rect bounds) {
    if (_bounds != bounds) {
      _bounds = bounds;
      _shader = widget.gradient.createShader(bounds);
    }
    return _shader!;
  }

  @override
  Widget build(BuildContext context) {
    return ShaderMask(
      shaderCallback: _callback,
      blendMode: BlendMode.dstIn,
      child: widget.child,
    );
  }
}

/// Ambient mood layer (v4.4) — the living sky behind the glass.
///
/// v4.2 replaced the flat 2D cartoon Lottie vectors with realistic
/// 3D transparent PNG overlays placed FULL-SCREEN edge-to-edge.
/// v4.3 blends them in properly, because the overlays still read
/// as static cut-outs with rough edges.
/// v4.13–v4.13.5 rebuild every mood on generated photorealistic
/// artwork + soft organic painter overlays (no shaders, no
/// cartoon icons):
///
/// * Khush — a photorealistic golden sunrise painting
///   (`assets/images/bg_khush.webp`, 9:16, v4.13): slate-blue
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
///   (`assets/images/bg_udaas.webp`, 9:16, v4.13): billowing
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
///   (`assets/images/bg_ghussa.webp`, 9:16, v4.13.2): a towering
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
/// * Thaka Hua — a photorealistic deep cosmic night painting
///   (`assets/images/bg_thaka.webp`, 9:16, v4.13.5): pitch
///   obsidian-black space blending into deep midnight indigo
///   and soft violet-blue nebula stardust, a realistic
///   silver-white crescent moon glowing softly in the
///   upper-left sky, a distant softly blurred ringed planet
///   on the right horizon, thousands of crisp pinpoint stars,
///   and serene dark mountain silhouettes at the very bottom
///   reflecting faint starlight — no text, no orb inside the
///   image. It breathes with a slow peaceful zoom
///   (scale 1.02 → 1.07 over 16 s, infinite reverse), plus a
///   soft silver-indigo moonlit halo pulsing gently over the
///   crescent moon, ultra-fine twinkling starlight sparkles
///   and a sleek shooting star every ~6 s. The v4.4 GPU
///   cosmos shader is DELETED, and so are the
///   moon_crescent_3d.png crescent overlay and the
///   planet_rings.png planet overlay — the artwork already
///   contains the moon and the planet inside the image, so
///   the overlays would double them.
/// * Pareshan — a photorealistic twilight fog forest painting
///   (`assets/images/bg_pareshan.webp`, 9:16, v4.13.4): deep
///   slate-indigo / muted lavender dusk sky, dim moonlight
///   beams through dense mist, pine ridges half-submerged in
///   thick rolling silver-violet valley fog, winding misty
///   paths below — no text, no orb inside the image. It
///   breathes with a slow hypnotic zoom + gentle sway
///   (scale 1.03 → 1.08, moveX -6 → +6 over 14 s), plus two
///   soft painter-based mist layers (Dhundh) drifting in
///   OPPOSING directions, a dim pulsing silver-lavender
///   light beam from the upper sky, and tiny softly blurred
///   mist motes on curved paths. The v4.3 tiled fog-bank
///   marquee is DELETED: its fog_bank.png tiles rendered as
///   flat cartoon mist shapes with visible vertical cut
///   lines. Zero tiles, zero cut lines, zero straight lines.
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
    int? cacheWidth,
    int? cacheHeight,
  }) {
    if (asset == null) return const SizedBox.shrink();
    final Widget image = Image.asset(
      asset,
      width: width,
      height: height,
      fit: fit,
      // v1.8.0 perf: decode at display size, not full
      // resolution — identical pixels on screen. v1.9.1:
      // explicit height bound + medium filter quality too.
      cacheWidth: cacheWidth,
      cacheHeight: cacheHeight,
      filterQuality: FilterQuality.medium,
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
  // (`assets/images/bg_khush.webp`, 9:16, no text, no orb, no
  // birds inside the image): slate-blue dawn sky, golden-rimmed
  // clouds, sun on the left horizon with sunbeams, hazy
  // mountains, golden valley mist, sunlit green-gold meadow
  // hills. It breathes with a slow zoom (scale 1.03 → 1.08
  // over 12 s, infinite reverse). If the PNG is missing the
  // mesh gradient underneath still shows — never a crash,
  // never a black screen.
  List<Widget> _khushLayers(double t, double w, double h) {
    return <Widget>[
      _breathingBackground('assets/images/bg_khush.webp', 'khush_sunrise'),
    ];
  }

  // -- Udaas: photorealistic dark storm valley artwork (v4.13). --
  //
  // The v4.12–v4.12.1 GPU storm shader is DELETED. The scene
  // is now a generated photorealistic painting
  // (`assets/images/bg_udaas.webp`, 9:16, no text, no orb, no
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
      _breathingBackground('assets/images/bg_udaas.webp', 'udaas_storm'),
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
  /// Thaka Hua (v4.13.5) breathes softer: scale 1.02 → 1.07
  /// over 16 s, no sway.
  Widget _breathingBackground(
    String asset,
    String key, {
    double scaleBegin = 1.03,
    double scaleEnd = 1.08,
    int durationMs = 12000,
    double moveX = 0.0,
  }) {
    // v1.8.0 perf: decode the full-screen artwork at screen
    // width (x1.1 headroom for the breathing scale) instead of
    // full resolution, and cache it in its own layer so the
    // scale/sway transforms composite instead of repainting.
    // Identical pixels on screen, far less memory + GPU work.
    final int decodeWidth = (MediaQuery.sizeOf(context).width *
            MediaQuery.devicePixelRatioOf(context) *
            1.1)
        .round();
    // v1.9.1: explicit height bound at the artwork's exact
    // 9:16 aspect, so the decode is identical to the v1.8.0
    // width-only decode — bounded on both axes, no distortion.
    final int decodeHeight = (decodeWidth * 16 / 9).round();
    final Widget image = RepaintBoundary(
      child: Image.asset(
        asset,
        fit: BoxFit.cover,
        cacheWidth: decodeWidth,
        cacheHeight: decodeHeight,
        filterQuality: FilterQuality.medium,
        errorBuilder: (context, error, stackTrace) =>
            const SizedBox.shrink(),
      ),
    );
    // NOTE: no `Widget` type annotation here — the inferred
    // type is `Animate`, and the flutter_animate effect
    // extensions (scale/moveX) live on `AnimateManager`, so
    // annotating as `Widget` would hide `.moveX()`.
    final animated = image
        .animate(onPlay: (controller) => controller.repeat(reverse: true))
        .scale(
          begin: Offset(scaleBegin, scaleBegin),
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
  // (v4.13.2, overlays reworked v4.13.3). --
  //
  // The v4.5 GPU volcanic storm shader is DELETED — its flat
  // brown/red sky is gone. The scene is now a generated
  // photorealistic painting (`assets/images/bg_ghussa.webp`,
  // 9:16, no text, no orb inside the image): a towering dark
  // volcanic peak in the center-background erupting with
  // bright molten orange-gold lava bursting from its crater,
  // glowing lava rivers flowing down the rocky slopes, thick
  // billowing ash smoke and steam. It breathes with an intense
  // zoom + wind sway (scale 1.03 → 1.09, moveX -8 → +8 over
  // 8 s, infinite reverse), plus a live 55 s volcano cycle:
  // a soft borderless lava heat pulse (warm orange-amber
  // radial glow, BlendMode.screen, opacity 0.15 → 0.35) over
  // the crater + lava rivers, and 2–3 soft smoke/steam wisps
  // rising from the lava streams. v4.13.3 DELETED every
  // line-drawing painter — the v4.13.2 streak sparks, wind
  // gusts, flame tongues and hard-edged lava-river bands all
  // read as fake straight vertical yellow lines over the
  // realistic art, so they are gone: ZERO straight lines,
  // zero streaks, zero hard vertical bands anywhere in this
  // scene. Everything sits behind the center red liquid orb
  // and the UI cards, and the fire glow rises *behind* the
  // solid frosted-glass bottom nav bar, never over the icons.
  List<Widget> _ghussaLayers(double t, double w, double h) {
    // The 55 s volcano cycle drives the lava heat pulse and
    // the rising smoke. The 60 s drift clock is unused here
    // now (v4.13.3 — the flame / spark / gust painters that
    // used it are deleted). Both values are read inside the
    // drift AnimatedBuilder, which ticks every frame, so the
    // 55 s loop stays live without a second AnimatedBuilder.
    final double v = _volcano.value;
    return <Widget>[
      // 1. The generated artwork, full-screen, breathing with
      // an intense zoom + wind sway. If the PNG is missing
      // the dark crimson mesh gradient underneath still shows
      // — never a crash, never a black screen.
      _breathingBackground(
        'assets/images/bg_ghussa.webp',
        'ghussa_artwork',
        scaleEnd: 1.09,
        durationMs: 8000,
        moveX: 8.0,
      ),
      // 2. Soft lava heat pulse — a borderless warm
      // orange-amber radial glow (BlendMode.screen, opacity
      // 0.15 → 0.35 on the 55 s loop) over the crater + lava
      // rivers, so the molten lava visibly breathes and
      // radiates heat. Soft edges only: no bands, no lines.
      Positioned.fill(
        child: CustomPaint(
          painter: _LavaHeatPulsePainter(v: v),
        ),
      ),
      // 3. Rising volcanic steam / smoke (Bhaap / Dhua) — 3
      // soft semi-transparent wisps drifting up from the hot
      // lava streams at the bottom, dissolving as they rise
      // (vertical ShaderMask fade).
      Positioned.fill(
        child: _CachedFadeMask(
          gradient: const LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: <Color>[
              Color(0x00FFFFFF),
              Color(0xFFFFFFFF),
            ],
            stops: <double>[0.0, 0.55],
          ),
          child: CustomPaint(
            painter: _SmokeWispPainter(v: v),
          ),
        ),
      ),
    ];
  }

  // -- Thaka Hua: photorealistic deep cosmic night artwork (v4.13.5). --
  //
  // The v4.4 GPU cosmos shader is DELETED — `shaders/cosmos_night.frag`
  // is gone, and so are the moon_crescent_3d.png crescent overlay
  // and the planet_rings.png planet overlay (the new artwork
  // already contains the crescent moon and the ringed planet
  // inside the image, so the overlays would double them). The
  // scene is now a generated photorealistic painting
  // (`assets/images/bg_thaka.webp`, 9:16, no text, no orb inside
  // the image): pitch obsidian-black space blending into deep
  // midnight indigo and soft violet-blue nebula stardust, a
  // realistic silver-white crescent moon glowing softly in the
  // upper-left sky, a distant softly blurred ringed planet on
  // the right horizon, thousands of crisp pinpoint stars, and
  // serene dark mountain silhouettes at the very bottom
  // reflecting faint starlight. It breathes with a slow
  // peaceful zoom (scale 1.02 → 1.07 over 16 s, infinite
  // reverse). On top of the artwork: a soft silver-indigo
  // moonlit halo pulsing gently over the crescent moon,
  // ultra-fine twinkling starlight sparkles, and a sleek
  // shooting star streaking gracefully across the upper sky
  // every ~6 s. No cartoon shapes, no thick lines, no
  // shaders. Everything sits behind the center orb and the
  // UI cards. If the PNG is missing the obsidian mesh
  // gradient underneath still shows — never a crash, never
  // a black screen.
  List<Widget> _thakaLayers(double t, double w, double h) {
    return <Widget>[
      // 1. The generated artwork, full-screen, breathing with
      // a slow peaceful zoom.
      _breathingBackground(
        'assets/images/bg_thaka.webp',
        'thaka_artwork',
        scaleBegin: 1.02,
        scaleEnd: 1.07,
        durationMs: 16000,
      ),
      // 2. Soft silver-indigo moonlit halo over the crescent
      // moon in the upper-left — a borderless radial glow
      // (BlendMode.screen, opacity 0.15 → 0.30) breathing
      // slowly on the 60 s drift clock.
      Positioned.fill(
        child: CustomPaint(
          painter: _ThakaMoonHaloPainter(t: t),
        ),
      ),
      // 3. Twinkling starlight sparkles + a shooting star
      // every ~6 s across the upper sky. Ultra-fine 1–2 px
      // soft radial glows only — no cartoon shapes, no thick
      // lines.
      Positioned.fill(
        child: CustomPaint(
          painter: _ThakaStarlightPainter(t: t),
        ),
      ),
    ];
  }

  // -- Pareshan: photorealistic twilight fog forest artwork (v4.13.4). --
  //
  // The v4.3 tiled fog-bank marquee is DELETED — the
  // fog_bank.png tiles rendered as flat cartoon mist shapes
  // with visible vertical cut lines where the copies met.
  // The scene is now a generated photorealistic painting
  // (`assets/images/bg_pareshan.webp`, 9:16, no text, no orb
  // inside the image): deep slate-indigo / muted lavender
  // dusk sky, dim diffused moonlight beams piercing faintly
  // through dense mist, silhouetted pine ridges
  // half-submerged in thick rolling silver-violet valley
  // fog, winding misty paths below. It breathes with a slow
  // hypnotic zoom + gentle sway (scale 1.03 → 1.08,
  // moveX -6 → +6 over 14 s, infinite reverse). On top of the
  // artwork: two soft painter-based mist layers (Dhundh)
  // drifting slowly in OPPOSING directions across the full
  // screen (v4.13.6 — full-screen, NOT two fixed banks: the
  // banks drew visible horizontal cut lines on device, so
  // the mist now has no mid-screen edge at all), a dim
  // pulsing silver-lavender light beam from the upper sky,
  // and tiny softly blurred mist motes floating on curved
  // paths. No straight lines, no hard circles, no tiles —
  // everything is soft radial mist. Everything sits behind
  // the center purple liquid orb and the UI cards.
  List<Widget> _pareshanLayers(double t, double w, double h) {
    return <Widget>[
      // 1. The generated artwork, full-screen, breathing with
      // a slow hypnotic zoom + gentle sway. If the PNG is
      // missing the dark violet mesh gradient underneath still
      // shows — never a crash, never a black screen.
      _breathingBackground(
        'assets/images/bg_pareshan.webp',
        'pareshan_artwork',
        scaleEnd: 1.08,
        durationMs: 14000,
        moveX: 6.0,
      ),
      // 2. Dim diffused moonlight pulse from the upper sky —
      // a soft silver-lavender radial glow (BlendMode.screen)
      // breathing slowly on the 60 s drift clock.
      Positioned.fill(
        child: CustomPaint(
          painter: _PareshanLightPainter(t: t),
        ),
      ),
      // 3. Living drifting foreground mist (Dhundh) — two
      // FULL-SCREEN soft mist layers rolling in OPPOSING
      // directions past the center purple orb (v4.13.6).
      //
      // WHY FULL-SCREEN: the v4.13.4 two fixed banks (mid
      // 0.34h–0.68h, lower 0.62h–0.92h) showed visible
      // straight horizontal cut lines on device — the
      // ShaderMask fade kinks (Mach bands) and the
      // uncorrelated blob fields at the bank edges read as
      // seams behind the weather pill and the orb row. A
      // full-screen layer has NO mid-screen edge at all:
      // every blob is a radial gradient fading to
      // transparent, so the mist can never draw a line.
      // The layers are weighted differently (one
      // mid-weighted, one lower-weighted) so the mid/lower
      // drift character is kept, but they overlap heavily
      // and dissolve into each other — no boundary
      // anywhere. Each layer only fades at the extreme
      // top/bottom of the SCREEN (0–10% / 90–100%,
      // multi-stop smoothstep-like ramp, so no kink reads
      // as a line) so no blob is ever clipped hard by the
      // screen edge. Soft radial-gradient mist blobs
      // (BlendMode.screen, opacity ~0.20).
      Positioned.fill(
        child: _CachedFadeMask(
          gradient: const LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: <Color>[
              Color(0x00FFFFFF),
              Color(0x8CFFFFFF),
              Color(0xFFFFFFFF),
              Color(0xFFFFFFFF),
              Color(0x8CFFFFFF),
              Color(0x00FFFFFF),
            ],
            stops: <double>[0.0, 0.05, 0.10, 0.90, 0.95, 1.0],
          ),
          child: CustomPaint(
            painter: _FogDriftPainter(
              t: t,
              reverse: false,
              seed: 4134,
              yMin: 0.05,
              yMax: 0.80,
            ),
          ),
        ),
      ),
      Positioned.fill(
        child: _CachedFadeMask(
          gradient: const LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: <Color>[
              Color(0x00FFFFFF),
              Color(0x8CFFFFFF),
              Color(0xFFFFFFFF),
              Color(0xFFFFFFFF),
              Color(0x8CFFFFFF),
              Color(0x00FFFFFF),
            ],
            stops: <double>[0.0, 0.05, 0.10, 0.90, 0.95, 1.0],
          ),
          child: CustomPaint(
            painter: _FogDriftPainter(
              t: t,
              reverse: true,
              seed: 134,
              yMin: 0.20,
              yMax: 0.95,
            ),
          ),
        ),
      ),
      // 4. Tiny softly blurred mist motes drifting gently on
      // curved paths (sin/cos) — no straight lines, no hard
      // circles.
      Positioned.fill(
        child: CustomPaint(
          painter: _MistMotePainter(t: t),
        ),
      ),
    ];
  }

  // -- Pur-Sukoon: photorealistic spring valley artwork (v4.13.7)
  //    behind the sakura branch + drifting petals. --
  //
  // The flat solid pale-pink background layer is replaced by a
  // generated photorealistic painting
  // (`assets/images/bg_sukoon.webp`, 9:16, no text, no orb, no
  // branch inside the image): pearl-blush / rose-ivory sky,
  // misted lavender-pink hills, a calm pond reflecting pink
  // clouds and cherry trees, soft-focus spring meadow with
  // scattered pink blossoms. It breathes gently (scale 1.02 →
  // 1.06 over 16 s, infinite reverse).
  //
  // The top-right cherry blossom (sakura) branch and the
  // drifting pink petals are PERFECT as they are and are NOT
  // touched: same asset, same position, same size, same sway,
  // same opacity — they now render on top of the artwork.
  // If the PNG is missing the pastel mesh gradient underneath
  // still shows — never a crash, never a black screen.
  List<Widget> _sukoonLayers(double t, double w, double h) {
    final double branchSize = (w * 0.88).clamp(300.0, 430.0);
    final double sway = 0.015 * math.sin(t * math.pi * 2 * 3);
    final List<Widget> layers = <Widget>[
      // 1. The generated artwork, full-screen at the very
      // bottom of the stack, breathing gently like a breeze.
      _breathingBackground(
        'assets/images/bg_sukoon.webp',
        'sukoon_artwork',
        scaleBegin: 1.02,
        scaleEnd: 1.06,
        durationMs: 16000,
      ),
      // 2. The realistic 3D sakura branch extending from the
      // top-right corner, swaying gently in the breeze.
      // UNTOUCHED since before v4.13.7.
      Positioned(
        top: -branchSize * 0.08,
        right: -branchSize * 0.12,
        width: branchSize,
        height: branchSize * 0.67,
        child: Transform.rotate(
          angle: sway,
          alignment: Alignment.topRight,
          child: _overlay(
            widget.theme.ambientOverlay,
            cacheWidth: (branchSize *
                    MediaQuery.devicePixelRatioOf(context))
                .round(),
            cacheHeight: (branchSize *
                    0.67 *
                    MediaQuery.devicePixelRatioOf(context))
                .round(),
          ),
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
              // v1.8.0 perf: every petal shares ONE small
              // decode (96 px) instead of the full sprite.
              child: _overlay(widget.theme.ambientSprite,
                  cacheWidth: 96, cacheHeight: 87),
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
    // v1.9.1 perf: capped at 32 streaks (was 36).
    return List<_RainStreak>.generate(32, (int i) {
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

  /// Pre-allocated streak paints (v1.9.1): only two depth
  /// variants exist, so paint() allocates nothing.
  static final Paint _nearPaint = Paint()
    ..color = const Color(0xFFDCE8FF).withValues(alpha: 0.22)
    ..strokeWidth = 1.4
    ..strokeCap = StrokeCap.round;
  static final Paint _farPaint = Paint()
    ..color = const Color(0xFFDCE8FF).withValues(alpha: 0.12)
    ..strokeWidth = 1.0
    ..strokeCap = StrokeCap.round;

  @override
  void paint(Canvas canvas, Size size) {
    // Gentle wind drift across one fall, in pixels.
    final double slant = size.width * 0.02;
    for (final _RainStreak s in _streaks) {
      final double p = (t * s.speed + s.phase) % 1.0;
      final double y = p * (size.height + s.length) - s.length;
      final double x = s.x * size.width - p * slant;
      canvas.drawLine(
        Offset(x, y),
        Offset(x - slant * 0.12, y + s.length),
        s.width > 1.2 ? _nearPaint : _farPaint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _RainPainter oldDelegate) =>
      t != oldDelegate.t;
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

/// Soft lava heat pulse (v4.13.3): a borderless warm
/// orange-amber glow breathing over the crater + lava
/// rivers, so the molten lava visibly radiates heat. Two
/// large radial gradients (crater + mid-slope flow) with
/// BlendMode.screen, opacity pulsing smoothly 0.15 → 0.35
/// on the 55 s volcano cycle [v]. Soft edges only — no
/// bands, no lines, no hard shapes: the v4.13.2 hard-edged
/// lava-river rects are deleted (they read as fake straight
/// vertical yellow lines over the realistic art).
class _LavaHeatPulsePainter extends CustomPainter {
  _LavaHeatPulsePainter({required this.v});

  /// 0..1 of the 55 s volcano cycle.
  final double v;

  @override
  void paint(Canvas canvas, Size size) {
    // Smooth breathing pulse: 0.15 at the trough, 0.35 at
    // the peak, one full breath per 55 s loop.
    final double pulse = 0.5 + 0.5 * math.sin(v * math.pi * 2);
    final double alpha = 0.15 + 0.20 * pulse;
    // Crater glow: the eruption at the center-background
    // peak, where the lava bursts.
    _glow(
      canvas,
      Offset(size.width * 0.50, size.height * 0.32),
      size.height * 0.42,
      const Color(0xFFFF9A3D),
      alpha,
    );
    // Mid-slope flow glow: the lava rivers running down
    // into the valley, slightly dimmer and a breath behind
    // the crater.
    final double flowPulse =
        0.5 + 0.5 * math.sin((v + 0.18) * math.pi * 2);
    _glow(
      canvas,
      Offset(size.width * 0.52, size.height * 0.62),
      size.height * 0.36,
      const Color(0xFFFF8A3D),
      0.10 + 0.18 * flowPulse,
    );
  }

  /// One borderless radial glow, fading to fully
  /// transparent at its edge.
  void _glow(
      Canvas canvas, Offset center, double radius, Color color, double alpha) {
    // v1.9.1: cached glow paint, zero per-frame allocation.
    _drawGlow(canvas, center, radius, color, alpha, threeStop: true);
  }

  @override
  bool shouldRepaint(covariant _LavaHeatPulsePainter oldDelegate) =>
      v != oldDelegate.v;
}

/// Rising volcanic steam & smoke (v4.13.2, brighter + warmer
/// v4.13.3): 3 soft semi-transparent wisps drifting up from
/// the hot lava streams at the bottom. Each wisp is a chain
/// of soft radial-gradient mist blobs (cheap fbm-free mist)
/// that grows and dissolves as it rises. Driven by the 55 s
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
        // Warm lava-lit smoke, additive (screen) so it reads
        // as glowing steam over the dark valley instead of
        // flat grey dust. Cached paint (v1.9.1).
        _drawGlow(canvas, Offset(cx, y), r, const Color(0xFFE6D5C2),
            0.28 * life);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _SmokeWispPainter oldDelegate) =>
      v != oldDelegate.v;
}

/// One drifting fog blob (v4.13.4): a soft radial-gradient
/// mist puff rolling across the screen.
class _FogBlob {
  const _FogBlob({
    required this.x,
    required this.y,
    required this.radius,
    required this.speed,
    required this.phase,
    required this.alpha,
  });

  /// Horizontal seed, 0..1 of the width.
  final double x;

  /// Vertical center within the band, 0..1 of the band height.
  final double y;

  /// Blob radius in pixels.
  final double radius;

  /// Drift cycles per 60 s clock.
  final double speed;

  /// Start offset in the cycle, 0..1.
  final double phase;

  /// Peak opacity, 0..1.
  final double alpha;
}

/// Living drifting foreground mist (Dhundh, v4.13.4, reworked
/// v4.13.6) — soft silver-violet mist blobs rolling slowly
/// across the FULL screen, in one direction ([reverse] flips
/// it). The blobs are pure radial gradients (BlendMode.screen,
/// opacity ~0.20): no tiles, no cut lines, no hard shapes.
/// v4.13.6: the painter no longer paints a fixed bank — the
/// layer is full-screen (see [_pareshanLayers]) so there is no
/// mid-screen edge to read as a line. [seed] picks the blob
/// field (cached per seed); [yMin]/[yMax] weight the field
/// toward the mid or lower screen. Driven by the 60 s drift
/// clock [t].
class _FogDriftPainter extends CustomPainter {
  _FogDriftPainter({
    required this.t,
    required this.reverse,
    required this.seed,
    required this.yMin,
    required this.yMax,
  }) : _blobs = _blobsFor(seed, yMin, yMax);

  /// 0..1 of the 60 s drift clock.
  final double t;

  /// True: the mist rolls left; false: it rolls right.
  final bool reverse;

  /// Blob-field seed (one field per layer, cached).
  final int seed;

  /// Vertical band the blobs live in, 0..1 of the height.
  final double yMin;

  /// Vertical band the blobs live in, 0..1 of the height.
  final double yMax;

  final List<_FogBlob> _blobs;

  static final Map<int, List<_FogBlob>> _cache =
      <int, List<_FogBlob>>{};

  static List<_FogBlob> _blobsFor(
      int seed, double yMin, double yMax) {
    return _cache.putIfAbsent(seed, () {
      final math.Random rand = math.Random(seed);
      return List<_FogBlob>.generate(10, (int i) {
        return _FogBlob(
          x: rand.nextDouble(),
          y: yMin + rand.nextDouble() * (yMax - yMin),
          radius: 90.0 + rand.nextDouble() * 130.0,
          speed: 0.6 + rand.nextDouble() * 0.5,
          phase: rand.nextDouble(),
          alpha: 0.10 + rand.nextDouble() * 0.10,
        );
      });
    });
  }

  @override
  void paint(Canvas canvas, Size size) {
    // One full crossing per ~60-100 s: slow, hypnotic drift.
    // The band is wider than the screen on both sides, so a
    // blob wraps seamlessly instead of popping in at an edge.
    final double span = size.width + 360.0;
    for (final _FogBlob b in _blobs) {
      final double q = (t * b.speed + b.phase) % 1.0;
      final double dir = reverse ? 1.0 - q : q;
      final double cx = dir * span - 180.0;
      final double cy = b.y * size.height;
      _drawGlow(canvas, Offset(cx, cy), b.radius,
          const Color(0xFFD8CFF2), b.alpha);
    }
  }

  @override
  bool shouldRepaint(covariant _FogDriftPainter oldDelegate) =>
      t != oldDelegate.t ||
      reverse != oldDelegate.reverse ||
      seed != oldDelegate.seed;
}

/// One floating mist mote (v4.13.4): a tiny softly blurred
/// droplet drifting on a curved path.
class _MistMote {
  const _MistMote({
    required this.x,
    required this.y,
    required this.phase,
    required this.speed,
    required this.radius,
    required this.sway,
    required this.alpha,
  });

  /// Horizontal seed, 0..1 of the width.
  final double x;

  /// Vertical seed, 0..1 of the height.
  final double y;

  /// Start offset in the cycle, 0..1.
  final double phase;

  /// Drift cycles per 60 s clock.
  final double speed;

  /// Soft glow radius in pixels (2–5).
  final double radius;

  /// Curved-path sway amplitude in pixels.
  final double sway;

  /// Peak opacity, 0..1.
  final double alpha;
}

/// Tiny softly blurred mist motes (v4.13.4) — silver-lavender
/// droplets floating gently on curved (sin/cos) paths across
/// the whole screen. Soft radial gradients only: no straight
/// lines, no hard circles. Driven by the 60 s drift clock [t].
class _MistMotePainter extends CustomPainter {
  _MistMotePainter({required this.t});

  /// 0..1 of the 60 s drift clock.
  final double t;

  static final List<_MistMote> _motes = _buildMotes();

  static List<_MistMote> _buildMotes() {
    final math.Random rand = math.Random(134);
    return List<_MistMote>.generate(14, (int i) {
      return _MistMote(
        x: rand.nextDouble(),
        y: rand.nextDouble(),
        phase: rand.nextDouble(),
        speed: 0.8 + rand.nextDouble() * 1.2,
        radius: 2.0 + rand.nextDouble() * 3.0,
        sway: 12.0 + rand.nextDouble() * 18.0,
        alpha: 0.10 + rand.nextDouble() * 0.10,
      );
    });
  }

  @override
  void paint(Canvas canvas, Size size) {
    for (final _MistMote m in _motes) {
      final double a = (t * m.speed + m.phase) * math.pi * 2;
      final double cx = m.x * size.width + math.sin(a) * m.sway;
      final double cy = m.y * size.height + math.cos(a * 0.7) * m.sway;
      // Gentle twinkle: the mote breathes in and out as it drifts.
      final double twinkle = 0.6 + 0.4 * math.sin(a * 2.0);
      _drawGlow(canvas, Offset(cx, cy), m.radius,
          const Color(0xFFE8E0F7), m.alpha * twinkle);
    }
  }

  @override
  bool shouldRepaint(covariant _MistMotePainter oldDelegate) =>
      t != oldDelegate.t;
}

/// Dim diffused moonlight pulse (v4.13.4) — a soft
/// silver-lavender radial glow breathing slowly over the
/// upper sky, so faint moonlight seems to pierce the mist.
/// BlendMode.screen, opacity pulsing 0.10 → 0.20 on the
/// 60 s drift clock [t]. Soft edges only — no beams with
/// hard edges, no lines.
class _PareshanLightPainter extends CustomPainter {
  _PareshanLightPainter({required this.t});

  /// 0..1 of the 60 s drift clock.
  final double t;

  @override
  void paint(Canvas canvas, Size size) {
    final double pulse = 0.5 + 0.5 * math.sin(t * math.pi * 2);
    final double alpha = 0.10 + 0.10 * pulse;
    // Main moonlight pool, upper-left sky.
    _glow(
      canvas,
      Offset(size.width * 0.32, -size.height * 0.04),
      size.height * 0.42,
      const Color(0xFFC9B8E8),
      alpha,
    );
    // A fainter second pool, upper-right, a breath behind.
    final double secondPulse =
        0.5 + 0.5 * math.sin((t + 0.35) * math.pi * 2);
    _glow(
      canvas,
      Offset(size.width * 0.72, -size.height * 0.02),
      size.height * 0.34,
      const Color(0xFFB9A6E0),
      0.06 + 0.06 * secondPulse,
    );
  }

  /// One borderless radial glow, fading to fully transparent
  /// at its edge.
  void _glow(
      Canvas canvas, Offset center, double radius, Color color, double alpha) {
    // v1.9.1: cached glow paint, zero per-frame allocation.
    _drawGlow(canvas, center, radius, color, alpha, threeStop: true);
  }

  @override
  bool shouldRepaint(covariant _PareshanLightPainter oldDelegate) =>
      t != oldDelegate.t;
}

/// Soft silver-indigo moonlit halo (v4.13.5) — a borderless
/// radial glow breathing gently over the crescent moon in the
/// upper-left of the generated Thaka artwork, so the moon
/// seems to glow. BlendMode.screen, opacity pulsing 0.15 →
/// 0.30 on the 60 s drift clock [t]. Soft edges only — no
/// beams with hard edges, no lines.
class _ThakaMoonHaloPainter extends CustomPainter {
  _ThakaMoonHaloPainter({required this.t});

  /// 0..1 of the 60 s drift clock.
  final double t;

  @override
  void paint(Canvas canvas, Size size) {
    final double pulse = 0.5 + 0.5 * math.sin(t * math.pi * 2);
    final double alpha = 0.15 + 0.15 * pulse;
    // The crescent moon in the artwork sits in the
    // upper-left sky (around 0.25w, 0.26h).
    _glow(
      canvas,
      Offset(size.width * 0.25, size.height * 0.26),
      size.height * 0.30,
      const Color(0xFFBFD4FF),
      alpha,
    );
    // A fainter second pool lower in the sky, a breath
    // behind the moon, so the halo never looks like a
    // single hard disc.
    final double secondPulse =
        0.5 + 0.5 * math.sin((t + 0.4) * math.pi * 2);
    _glow(
      canvas,
      Offset(size.width * 0.38, size.height * 0.42),
      size.height * 0.22,
      const Color(0xFF9FA8E8),
      0.06 + 0.06 * secondPulse,
    );
  }

  /// One borderless radial glow, fading to fully transparent
  /// at its edge.
  void _glow(
      Canvas canvas, Offset center, double radius, Color color, double alpha) {
    // v1.9.1: cached glow paint, zero per-frame allocation.
    _drawGlow(canvas, center, radius, color, alpha, threeStop: true);
  }

  @override
  bool shouldRepaint(covariant _ThakaMoonHaloPainter oldDelegate) =>
      t != oldDelegate.t;
}

/// One twinkling starlight sparkle (v4.13.5): an ultra-fine
/// soft starlight dot drifting nowhere — it only twinkles
/// in place, so the night sky shimmers without any motion
/// that could read as a cartoon shape.
class _ThakaSparkle {
  const _ThakaSparkle({
    required this.x,
    required this.y,
    required this.phase,
    required this.speed,
    required this.radius,
    required this.alpha,
  });

  /// Horizontal seed, 0..1 of the width.
  final double x;

  /// Vertical seed, 0..1 of the height (upper sky biased).
  final double y;

  /// Start offset in the cycle, 0..1.
  final double phase;

  /// Twinkle cycles per 60 s clock.
  final double speed;

  /// Soft glow radius in pixels (1–2).
  final double radius;

  /// Peak opacity, 0..1.
  final double alpha;
}

/// Twinkling starlight + shooting star (v4.13.5) — ultra-fine
/// 1–2 px softly pulsing starlight sparkles scattered across
/// the upper sky, plus one sleek diagonal shooting star
/// streaking gracefully every ~6 s. The streak is a thin,
/// soft-edged, fading diagonal with a glowing head (a
/// linear-gradient line with a round cap, never a thick bar,
/// never a hard straight line). Driven by the 60 s drift
/// clock [t]: 10 shooting-star windows per clock, one star
/// per window, so a star falls about every 6 s. No cartoon
/// shapes, no thick lines.
class _ThakaStarlightPainter extends CustomPainter {
  _ThakaStarlightPainter({required this.t});

  /// 0..1 of the 60 s drift clock.
  final double t;

  static final List<_ThakaSparkle> _sparkles = _buildSparkles();

  static List<_ThakaSparkle> _buildSparkles() {
    final math.Random rand = math.Random(4135);
    // v1.9.1 perf: capped at 32 sparkles (was 36).
    return List<_ThakaSparkle>.generate(32, (int i) {
      return _ThakaSparkle(
        x: rand.nextDouble(),
        // Upper two-thirds of the sky, where the stars are.
        y: rand.nextDouble() * 0.66,
        phase: rand.nextDouble(),
        speed: 0.8 + rand.nextDouble() * 1.6,
        radius: 1.0 + rand.nextDouble() * 1.0,
        alpha: 0.12 + rand.nextDouble() * 0.18,
      );
    });
  }

  @override
  void paint(Canvas canvas, Size size) {
    // 1. Twinkling sparkles — soft radial glows that breathe
    // in and out in place.
    for (final _ThakaSparkle s in _sparkles) {
      final double a = (t * s.speed + s.phase) * math.pi * 2;
      final double twinkle = 0.55 + 0.45 * math.sin(a);
      final Offset c = Offset(s.x * size.width, s.y * size.height);
      _drawGlow(canvas, c, s.radius, const Color(0xFFE8ECFF),
          s.alpha * twinkle);
    }

    // 2. Shooting star — one per ~6 s window. The window
    // index seeds a slight variation in the start point, so
    // no two falls trace the exact same line.
    const double windowsPerClock = 10.0;
    final double window = t * windowsPerClock;
    final int k = window.floor();
    final double p = window - k;
    // Visible only during the first ~22% of each window
    // (~1.3 s), fading in fast and out gently.
    if (p > 0.22) return;
    final double envelope = math.sin((p / 0.22) * math.pi);
    if (envelope <= 0.02) return;
    final double jitter =
        (math.sin(k * 12.9898) * 43758.5453) % 1.0 * 0.10;
    final double startX = size.width * (0.72 + jitter);
    final double startY = size.height * (0.06 + jitter * 0.5);
    // The head travels diagonally down-left across the upper
    // sky as the window progresses.
    final double travel = p / 0.22;
    final double headX = startX - travel * size.width * 0.38;
    final double headY = startY + travel * size.height * 0.20;
    // The tail trails up-right behind the head.
    final double tailLen = size.width * 0.16;
    final double tailX = headX + tailLen * 0.82;
    final double tailY = headY - tailLen * 0.55;
    // v1.9.1: streak paint cached per length + envelope bucket
    // (gradient in local space, canvas translated/rotated to
    // the streak) — no per-frame Paint/shader allocation.
    final double dx = headX - tailX;
    final double dy = headY - tailY;
    final double len = math.sqrt(dx * dx + dy * dy);
    canvas.save();
    canvas.translate(tailX, tailY);
    canvas.rotate(math.atan2(dy, dx));
    canvas.drawLine(
        Offset.zero, Offset(len, 0), _streakPaint(len, envelope));
    canvas.restore();
    // Glowing head — a soft radial glow, not a hard dot.
    _drawGlow(canvas, Offset(headX, headY), 3.0,
        const Color(0xFFFFFFFF), 0.9 * envelope);
  }

  /// Cached streak paints keyed by streak length + envelope
  /// bucket (v1.9.1) — the gradient lives in local space
  /// (0,0) → (len,0); paint() translates/rotates into it.
  static final Map<int, Paint> _streakCache = <int, Paint>{};

  static Paint _streakPaint(double len, double envelope) {
    final int bucket = (envelope * 16).round().clamp(0, 16);
    final int key = len.round() * 32 + bucket;
    return _streakCache.putIfAbsent(key, () {
      final double e = bucket / 16;
      return Paint()
        ..shader = ui.Gradient.linear(
          Offset.zero,
          Offset(len.roundToDouble(), 0),
          <Color>[
            const Color(0xFFDCE8FF).withValues(alpha: 0.0),
            const Color(0xFFDCE8FF).withValues(alpha: 0.55 * e),
            const Color(0xFFFFFFFF).withValues(alpha: 0.85 * e),
          ],
          const <double>[0.0, 0.75, 1.0],
        )
        ..strokeWidth = 1.6
        ..strokeCap = StrokeCap.round
        ..blendMode = BlendMode.screen;
    });
  }

  @override
  bool shouldRepaint(covariant _ThakaStarlightPainter oldDelegate) =>
      t != oldDelegate.t;
}

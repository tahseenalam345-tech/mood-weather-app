import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:material_ui/material_ui.dart';

import '../models/mood.dart';
import '../theme/mood_theme.dart';

/// The big 3D liquid orb hero (v5 — real-time GPU fluid shader).
///
/// Each mood has its own 3D liquid splash in `assets/images/` (for
/// example `hero_khush.webp`). When the `shaders/liquid_orb.frag`
/// GPU program and the mood's PNG texture are available, the orb is
/// rendered via [FragmentProgram] + [CustomPaint] at 60 fps:
/// multi-layered sinusoidal + simplex noise distorts the inner
/// vortex swirls and outer splash droplets, while moving specular
/// light-glint ripples shimmer across the glossy ridges—without
/// stretching the outer bounding box.
///
/// Fallback chain, so the app never crashes or shows a broken image:
/// if `FragmentProgram.fromAsset` fails (e.g. older emulators) or a
/// PNG is absent, it gracefully falls back to `Image.asset` →
/// `hero_liquid_orb.webp` → [_FallbackOrb].
class LiquidOrbHero extends StatefulWidget {
  const LiquidOrbHero({
    super.key,
    required this.mood,
    required this.theme,
    this.chip,
    this.breathing = false,
  });

  final Mood mood;
  final MoodTheme theme;

  /// Live-weather chip, shown overlapping the orb's bottom-right.
  final Widget? chip;

  /// v1.5.0 — guided 4-7-8 breathing mode: when true, the idle
  /// float/scale/rotate loop is replaced by the breathing scale
  /// cycle (inhale 4s → hold 7s → exhale 8s, repeating) with a
  /// phase pill on top and a gentle haptic pulse at each phase
  /// change. Widget-level scale only — the shaders are untouched.
  final bool breathing;

  /// Mood-driven fluid turbulence speed (`uSpeed` shader uniform).
  /// Higher energy moods (`Ghussa`, `Pareshan`) swirl faster; calm
  /// moods (`Pur-Sukoon`, `Thaka Hua`) ripple gently.
  static double fluidSpeedFor(Mood mood) {
    switch (mood) {
      case Mood.ghussa:
        return 1.85;
      case Mood.pareshan:
        return 1.45;
      case Mood.khush:
        return 1.15;
      case Mood.udaas:
        return 0.85;
      case Mood.thakaHua:
        return 0.55;
      case Mood.purSukoon:
        return 0.45;
    }
  }

  @override
  State<LiquidOrbHero> createState() => _LiquidOrbHeroState();
}

class _LiquidOrbHeroState extends State<LiquidOrbHero>
    with SingleTickerProviderStateMixin {
  static Future<ui.FragmentProgram?>? _sharedProgramFuture;

  ui.FragmentProgram? _program;
  bool _shaderFailed = false;

  /// v1.5.0 — 4-7-8 breathing cycle: one 19 s loop (inhale 4 s,
  /// hold 7 s, exhale 8 s), repeating until breathing mode exits.
  /// The scale runs 1.0 → 1.18 → 1.0; the phase label + haptic
  /// pulse follow the controller value (see [_onBreathTick]).
  static const double _breathCycleSeconds = 19.0;
  late final AnimationController _breathController;
  late final Animation<double> _breathScale;
  String _breathPhase = 'Inhale…';

  static Future<ui.FragmentProgram?> _loadProgram() {
    return _sharedProgramFuture ??= ui.FragmentProgram.fromAsset(
      'shaders/liquid_orb.frag',
    ).then<ui.FragmentProgram?>((p) => p).catchError((Object _) => null);
  }

  @override
  void initState() {
    super.initState();
    _breathController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 19000),
    );
    _breathScale = TweenSequence<double>(<TweenSequenceItem<double>>[
      TweenSequenceItem<double>(
        tween: Tween<double>(
          begin: 1.0,
          end: 1.18,
        ).chain(CurveTween(curve: Curves.easeInOut)),
        weight: 4,
      ),
      TweenSequenceItem<double>(tween: ConstantTween<double>(1.18), weight: 7),
      TweenSequenceItem<double>(
        tween: Tween<double>(
          begin: 1.18,
          end: 1.0,
        ).chain(CurveTween(curve: Curves.easeInOut)),
        weight: 8,
      ),
    ]).animate(_breathController);
    _breathController.addListener(_onBreathTick);
    if (widget.breathing) _breathController.repeat();
    _initShader();
  }

  /// Phase tracking for the breathing cycle: the label updates
  /// and ONE gentle haptic pulse fires at each phase transition
  /// (medium on inhale — the cue to breathe in — light on hold
  /// and exhale). Nothing fires during a phase, so there is no
  /// buzz storm; and no chime audio — there is no chime file in
  /// the app, so cues are haptic-only (v1.5.0).
  void _onBreathTick() {
    if (!widget.breathing) return;
    final double t = _breathController.value * _breathCycleSeconds;
    final String phase = t < 4
        ? 'Inhale…'
        : t < 11
        ? 'Hold…'
        : 'Exhale…';
    if (phase == _breathPhase) return;
    _breathPhase = phase;
    if (phase == 'Inhale…') {
      unawaited(HapticFeedback.mediumImpact());
    } else {
      unawaited(HapticFeedback.lightImpact());
    }
    if (mounted) setState(() {});
  }

  @override
  void didUpdateWidget(covariant LiquidOrbHero oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.breathing == oldWidget.breathing) return;
    if (widget.breathing) {
      // Fresh cycle from the inhale, so the phase label and the
      // scale always start together.
      _breathPhase = 'Inhale…';
      _breathController.repeat();
    } else {
      _breathController.stop();
      _breathController.reset();
    }
  }

  @override
  void dispose() {
    _breathController.removeListener(_onBreathTick);
    _breathController.dispose();
    super.dispose();
  }

  Future<void> _initShader() async {
    final ui.FragmentProgram? program = await _loadProgram();
    if (!mounted) return;
    setState(() {
      _program = program;
      _shaderFailed = program == null;
    });
  }

  @override
  Widget build(BuildContext context) {
    // v4.5 — the hero scales with the screen: 24% of the screen
    // height (~203 px on a 390x844 phone, ~195-210 px on
    // standard mobile screens), so the greeting, weather stats,
    // quote and BOTH rows of mood orbs fit above the bottom nav
    // with zero scrolling. The old fixed 300 px box pushed the
    // second orb row below the fold.
    final double heroH = MediaQuery.of(context).size.height * 0.24;
    final double glowSize = heroH;

    // The mood cross-fade orb (shader / PNG / gradient fallback).
    final Widget orbView = AnimatedSwitcher(
      duration: const Duration(milliseconds: 600),
      switchInCurve: Curves.easeInOut,
      switchOutCurve: Curves.easeInOut,
      transitionBuilder: (child, animation) => FadeTransition(
        opacity: animation,
        child: ScaleTransition(
          scale: animation.drive(
            Tween<double>(
              begin: 0.96,
              end: 1.0,
            ).chain(CurveTween(curve: Curves.easeOut)),
          ),
          child: child,
        ),
      ),
      child: _ShaderOrbView(
        key: ValueKey<String>(widget.mood.heroAsset),
        mood: widget.mood,
        theme: widget.theme,
        program: _shaderFailed ? null : _program,
        targetHeight: heroH,
      ),
    );

    // v1.5.0 — breathing mode REPLACES the idle float/scale/
    // rotate loop with the 4-7-8 scale cycle: the two scales
    // would fight if both ran, so only one motion wrapper is
    // ever applied.
    final Widget orbMotion = widget.breathing
        ? AnimatedBuilder(
            animation: _breathScale,
            builder: (context, child) =>
                Transform.scale(scale: _breathScale.value, child: child),
            child: orbView,
          )
        : orbView
              .animate(onPlay: (controller) => controller.repeat(reverse: true))
              .moveY(
                begin: -6,
                end: 6,
                duration: 3500.ms,
                curve: Curves.easeInOut,
              )
              .scaleXY(
                begin: 0.97,
                end: 1.03,
                duration: 4000.ms,
                curve: Curves.easeInOut,
              )
              .rotate(
                begin: -0.0048,
                end: 0.0048,
                duration: 4000.ms,
                curve: Curves.easeInOut,
              );

    return SizedBox(
      width: 320,
      height: heroH,
      child: Stack(
        alignment: Alignment.center,
        children: [
          // Soft glow behind the orb, tinted by the mood.
          AnimatedContainer(
            duration: const Duration(milliseconds: 600),
            curve: Curves.easeInOut,
            width: glowSize,
            height: glowSize,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: RadialGradient(
                colors: [
                  widget.theme.orbGlow.withValues(alpha: 0.45),
                  widget.theme.orbGlow.withValues(alpha: 0.0),
                ],
              ),
            ),
          ),
          // Gentle 3-axis float + mood cross-fade around the GPU-shaded
          // liquid orb (or static/gradient fallback) — or the
          // 4-7-8 breathing scale in breathing mode (see above).
          orbMotion,
          // v1.5.0 — breathing phase pill (top centre, clear of
          // the weather chip at bottom-right): Inhale… / Hold… /
          // Exhale…, following the scale cycle.
          if (widget.breathing)
            Positioned(
              top: 0,
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: Colors.black.withValues(
                    alpha: 0.55,
                  ), // v1.12.1: was 0.35
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(
                    color: Colors.white.withValues(alpha: 0.35),
                    width: 1,
                  ),
                ),
                child: Text(
                  '$_breathPhase  ·  4-7-8',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.5,
                  ),
                ),
              ),
            ),
          // Live-weather chip overlapping the bottom-right.
          if (widget.chip != null)
            Positioned(right: 8, bottom: 8, child: widget.chip!),
        ],
      ),
    );
  }
}

/// Renders one mood's hero orb through `shaders/liquid_orb.frag` at 60 fps
/// once both the [FragmentProgram] and the mood's [ui.Image] texture are
/// resolved, falling back cleanly to `Image.asset` / [_FallbackOrb].
class _ShaderOrbView extends StatefulWidget {
  const _ShaderOrbView({
    super.key,
    required this.mood,
    required this.theme,
    required this.program,
    required this.targetHeight,
  });

  final Mood mood;
  final MoodTheme theme;
  final ui.FragmentProgram? program;

  /// Render height of the orb (v4.5 — 24% of the screen height,
  /// so the whole home screen fits above the bottom nav).
  final double targetHeight;

  @override
  State<_ShaderOrbView> createState() => _ShaderOrbViewState();
}

class _ShaderOrbViewState extends State<_ShaderOrbView>
    with SingleTickerProviderStateMixin {
  late final Ticker _ticker;
  final ValueNotifier<double> _timeSeconds = ValueNotifier<double>(0.0);

  ui.FragmentShader? _shader;
  ImageStream? _imageStream;
  ImageStreamListener? _imageListener;
  ImageInfo? _imageInfo;
  bool _triedFallbackAsset = false;
  bool _imageFailed = false;

  @override
  void initState() {
    super.initState();
    _syncShader();
    _ticker = createTicker((Duration elapsed) {
      if (_shader != null && _imageInfo != null) {
        _timeSeconds.value = elapsed.inMicroseconds / 1000000.0;
      }
    });
    _ticker.start();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_imageStream == null && !_imageFailed) {
      _resolveAsset(widget.mood.heroAsset);
    }
  }

  @override
  void didUpdateWidget(covariant _ShaderOrbView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.program != oldWidget.program) {
      _syncShader();
    }
    if (widget.mood != oldWidget.mood) {
      _triedFallbackAsset = false;
      _imageFailed = false;
      _resolveAsset(widget.mood.heroAsset);
    }
  }

  void _syncShader() {
    _shader?.dispose();
    _shader = null;
    if (widget.program != null) {
      try {
        _shader = widget.program!.fragmentShader();
      } catch (_) {
        _shader = null;
      }
    }
  }

  void _resolveAsset(String assetPath) {
    _detachStream();
    // v1.8.0 perf: decode the shader texture at display
    // height instead of full resolution — the shader samples
    // it at exactly this size, so pixels are identical.
    final int decodeSize =
        (widget.targetHeight * MediaQuery.devicePixelRatioOf(context)).round();
    final ImageStream stream = ResizeImage(
      AssetImage(assetPath),
      width: decodeSize,
      height: decodeSize,
    ).resolve(createLocalImageConfiguration(context));
    _imageStream = stream;
    _imageListener = ImageStreamListener(
      (ImageInfo info, bool synchronousCall) {
        if (!mounted) {
          info.dispose();
          return;
        }
        final ImageInfo? old = _imageInfo;
        setState(() => _imageInfo = info);
        old?.dispose();
      },
      onError: (Object error, StackTrace? stackTrace) {
        if (!mounted) return;
        if (!_triedFallbackAsset &&
            assetPath != 'assets/images/hero_liquid_orb.webp') {
          _triedFallbackAsset = true;
          _resolveAsset('assets/images/hero_liquid_orb.webp');
        } else {
          setState(() => _imageFailed = true);
        }
      },
    );
    stream.addListener(_imageListener!);
  }

  void _detachStream() {
    if (_imageStream != null && _imageListener != null) {
      _imageStream!.removeListener(_imageListener!);
    }
    _imageStream = null;
    _imageListener = null;
  }

  @override
  void dispose() {
    _ticker.dispose();
    _timeSeconds.dispose();
    _detachStream();
    _imageInfo?.dispose();
    _imageInfo = null;
    _shader?.dispose();
    _shader = null;
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ui.FragmentShader? shader = _shader;
    final ui.Image? image = _imageInfo?.image;

    if (shader != null && image != null && !_imageFailed) {
      final double imgW = image.width.toDouble();
      final double imgH = image.height.toDouble();
      final double aspect = imgH > 0 ? imgW / imgH : 1.0;
      final double targetH = widget.targetHeight;
      final double targetW = (targetH * aspect).clamp(120.0, 300.0);

      return RepaintBoundary(
        child: SizedBox(
          width: targetW,
          height: targetH,
          child: CustomPaint(
            size: Size(targetW, targetH),
            painter: _LiquidOrbShaderPainter(
              shader: shader,
              image: image,
              timeSeconds: _timeSeconds,
              speed: LiquidOrbHero.fluidSpeedFor(widget.mood),
            ),
          ),
        ),
      );
    }

    // Fallback when shader hasn't compiled, failed on an older GPU, or
    // the PNG asset is missing.
    final int decodeSize =
        (widget.targetHeight * MediaQuery.devicePixelRatioOf(context)).round();
    return Image.asset(
      widget.mood.heroAsset,
      height: widget.targetHeight,
      fit: BoxFit.contain,
      cacheWidth: decodeSize,
      cacheHeight: decodeSize,
      filterQuality: FilterQuality.medium,
      errorBuilder: (context, error, stackTrace) => Image.asset(
        'assets/images/hero_liquid_orb.webp',
        height: widget.targetHeight,
        fit: BoxFit.contain,
        cacheWidth: decodeSize,
        cacheHeight: decodeSize,
        filterQuality: FilterQuality.medium,
        errorBuilder: (context, error, stackTrace) =>
            _FallbackOrb(theme: widget.theme, size: widget.targetHeight * 0.83),
      ),
    );
  }
}

class _LiquidOrbShaderPainter extends CustomPainter {
  _LiquidOrbShaderPainter({
    required this.shader,
    required this.image,
    required this.timeSeconds,
    required this.speed,
  }) : super(repaint: timeSeconds);

  final ui.FragmentShader shader;
  final ui.Image image;
  final ValueNotifier<double> timeSeconds;
  final double speed;

  /// Pre-allocated (v1.9.1): no Paint() allocation per frame.
  final Paint _paint = Paint();

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    shader
      ..setFloat(0, size.width)
      ..setFloat(1, size.height)
      ..setFloat(2, timeSeconds.value)
      ..setFloat(3, speed)
      ..setImageSampler(0, image);

    _paint.shader = shader;
    canvas.drawRect(Offset.zero & size, _paint);
  }

  @override
  bool shouldRepaint(covariant _LiquidOrbShaderPainter oldDelegate) {
    return oldDelegate.shader != shader ||
        oldDelegate.image != image ||
        oldDelegate.speed != speed;
  }
}

/// Gradient glass orb shown only when the hero PNG is missing (a
/// fresh pull before the delivered asset files are placed). Keeps the
/// home screen usable instead of a broken image.
class _FallbackOrb extends StatelessWidget {
  const _FallbackOrb({required this.theme, required this.size});

  final MoodTheme theme;

  /// Diameter of the orb (v4.5 — 83% of the hero height).
  final double size;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: RadialGradient(
          center: const Alignment(-0.35, -0.45),
          radius: 1.0,
          colors: [
            Colors.white.withValues(alpha: 0.85),
            theme.orbGlow.withValues(alpha: 0.55),
            theme.orbBase.withValues(alpha: 0.35),
            theme.orbBase.withValues(alpha: 0.15),
          ],
          stops: const [0.0, 0.35, 0.7, 1.0],
        ),
        border: Border.all(
          color: Colors.white.withValues(alpha: 0.65),
          width: 1.5,
        ),
        boxShadow: [
          BoxShadow(
            color: theme.orbGlow.withValues(alpha: 0.35),
            blurRadius: 36,
            spreadRadius: 2,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: Stack(
        children: [
          Positioned(
            top: size * 0.14,
            left: size * 0.185,
            child: Transform.rotate(
              angle: -0.5,
              child: Container(
                width: size * 0.34,
                height: size * 0.16,
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.85),
                  borderRadius: BorderRadius.circular(size * 0.08),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../models/mood.dart';
import '../theme/mood_theme.dart';

/// The big 3D liquid orb hero.
///
/// Each mood has its own 3D liquid splash in `assets/images/` (for
/// example `hero_khush.webp`), rendered as STATIC artwork with a
/// lightweight "alive" float/breathe/tilt loop on the orb only
/// (v1.13.1 — the v5 real-time GPU fluid shader and its
/// continuous ticker stay gone; the background image stays
/// static, so the only per-frame work is three cheap transforms
/// on one RepaintBoundary-isolated image). The loop pauses
/// while scrolling (PauseOnScroll in Home).
///
/// Fallback chain, so the app never crashes or shows a broken
/// image: mood artwork → `hero_liquid_orb.webp` → [_FallbackOrb].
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

  /// Mood energy ranking (kept from the shader era; higher =
  /// higher-energy mood). No longer drives a shader uniform.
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
    with TickerProviderStateMixin {
  /// v1.13.1 — "alive" idle loop for the center orb only: one
  /// 4 s controller, repeating in reverse with easeInOut,
  /// driving a gentle vertical float (-7 → +7 px), a subtle
  /// breathing scale (0.97 → 1.03) and a slight organic tilt
  /// (-0.025 → +0.025 rad) together. Replaces the v1.13.0
  /// scale-only pulse — one controller, no stacked animations.
  /// Pauses while scrolling via PauseOnScroll (TickerMode
  /// mutes this state's tickers) and suspends during 4-7-8
  /// breathing so the two scales never fight.
  late final AnimationController _aliveController;
  late final Animation<double> _aliveCurve;

  /// v1.5.0 — 4-7-8 breathing cycle: one 19 s loop (inhale 4 s,
  /// hold 7 s, exhale 8 s), repeating until breathing mode exits.
  /// The scale runs 1.0 → 1.18 → 1.0; the phase label + haptic
  /// pulse follow the controller value (see [_onBreathTick]).
  static const double _breathCycleSeconds = 19.0;
  late final AnimationController _breathController;
  late final Animation<double> _breathScale;
  String _breathPhase = 'Inhale…';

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
    _aliveController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 4),
    );
    _aliveCurve = CurvedAnimation(
      parent: _aliveController,
      curve: Curves.easeInOut,
    );
    if (widget.breathing) {
      _breathController.repeat();
    } else {
      _aliveController.repeat(reverse: true);
    }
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
      // scale always start together. The alive loop suspends
      // so it never fights the breathing scale.
      _aliveController.stop();
      _breathPhase = 'Inhale…';
      _breathController.repeat();
    } else {
      _breathController.stop();
      _breathController.reset();
      // Resume the alive loop from its current value — no jump.
      _aliveController.repeat(reverse: true);
    }
  }

  @override
  void dispose() {
    _aliveController.dispose();
    _breathController.removeListener(_onBreathTick);
    _breathController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // v1.14.0 — the hero scales with screen height inside a
    // compact-safe clamp: 140.8 px at 640 px tall, 201.3 px at
    // 915 px tall. The old unclamped 24% grew to ~220 px on
    // tall phones and pushed the mood grid down.
    final double heroH = (MediaQuery.sizeOf(context).height * 0.22).clamp(
      140.0,
      210.0,
    );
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
      child: _StaticOrbView(
        key: ValueKey<String>(widget.mood.heroAsset),
        mood: widget.mood,
        theme: widget.theme,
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
        // v1.13.1: lightweight "alive" loop on the center orb
        // only — float + breathing scale + tilt from the one
        // 4 s easeInOut controller, transforms around a
        // RepaintBoundary-isolated static image. Paused on
        // scroll by PauseOnScroll in Home (TickerMode).
        : AnimatedBuilder(
            animation: _aliveCurve,
            builder: (context, child) {
              final double t = _aliveCurve.value;
              return Transform.translate(
                offset: Offset(0, -7.0 + 14.0 * t),
                child: Transform.scale(
                  scale: 0.97 + 0.06 * t,
                  child: Transform.rotate(
                    angle: -0.025 + 0.05 * t,
                    child: child,
                  ),
                ),
              );
            },
            child: RepaintBoundary(child: orbView),
          );

    return LayoutBuilder(
      builder: (context, constraints) => SizedBox(
        // Never force the old fixed 320 px stage into a
        // narrower content column (280 px on a 320 px phone).
        width: constraints.maxWidth < 320 ? constraints.maxWidth : 320,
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
            // Alive float/breathe/tilt + mood cross-fade around
            // the static liquid orb artwork — or the 4-7-8
            // breathing scale in breathing mode (see above).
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
                    maxLines: 1,
                    softWrap: false,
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
      ),
    );
  }
}

/// Renders one mood's hero orb as static artwork (v1.13.0),
/// decoded at display size, falling back cleanly to
/// `hero_liquid_orb.webp` / [_FallbackOrb].
class _StaticOrbView extends StatelessWidget {
  const _StaticOrbView({
    super.key,
    required this.mood,
    required this.theme,
    required this.targetHeight,
  });

  final Mood mood;
  final MoodTheme theme;

  /// Render height of the orb (v4.5 — 24% of the screen height,
  /// so the whole home screen fits above the bottom nav).
  final double targetHeight;

  @override
  Widget build(BuildContext context) {
    final int decodeSize =
        (targetHeight * MediaQuery.devicePixelRatioOf(context)).round();
    return RepaintBoundary(
      child: Image.asset(
        mood.heroAsset,
        height: targetHeight,
        fit: BoxFit.contain,
        cacheWidth: decodeSize,
        cacheHeight: decodeSize,
        filterQuality: FilterQuality.medium,
        errorBuilder: (context, error, stackTrace) => Image.asset(
          'assets/images/hero_liquid_orb.webp',
          height: targetHeight,
          fit: BoxFit.contain,
          cacheWidth: decodeSize,
          cacheHeight: decodeSize,
          filterQuality: FilterQuality.medium,
          errorBuilder: (context, error, stackTrace) =>
              _FallbackOrb(theme: theme, size: targetHeight * 0.83),
        ),
      ),
    );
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

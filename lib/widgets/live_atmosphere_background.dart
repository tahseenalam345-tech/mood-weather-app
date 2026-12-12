import 'dart:async';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../models/mood.dart';
import '../theme/mood_theme.dart';
import 'ambient_layer.dart';
import 'scroll_activity.dart';
import 'tap_ripple_layer.dart';

/// Clean, dreamy illustrated atmosphere (v4.5).
///
/// The atmosphere is fully illustrated — a soft pastel mesh
/// gradient, realistic 3D transparent PNG overlays animated
/// full-screen edge-to-edge per mood, a photorealistic sunrise
/// painting for Khush, a photorealistic storm-valley painting
/// for Udaas, a photorealistic volcanic storm-valley painting
/// for Ghussa (v4.13.1), a photorealistic twilight fog forest
/// painting for Pareshan (v4.13.4), a photorealistic deep cosmic
/// night painting for Thaka Hua (v4.13.5), a photorealistic
/// spring valley painting for Pur-Sukoon (v4.13.7, layered under
/// the sakura branch + petals),
/// and the 3D liquid orb PNG in the hero area (that PNG lives in
/// [LiquidOrbHero], on top of this layer).
///
/// Layer order, bottom to top:
/// 1. a static pastel gradient — the base, cross-fading over
///    600 ms when the mood changes (v1.13.0: the continuously
///    animated mesh-gradient shader and the accelerometer tilt
///    parallax are gone — Settings-style lightweight rendering);
/// 2. [AmbientLayer] — the mood's overlay atmosphere (sunrise
///    artwork, storm-valley artwork + rain, volcanic artwork +
///    lava glow + smoke, cosmic night artwork + starlight,
///    drifting fog, sakura + petals) in a non-interactive
///    [IgnorePointer] layer; the artwork itself is a static
///    screen-cached image and the lightweight particle overlays
///    pause the instant scrolling starts ([PauseOnScroll]);
/// 3. the Udaas lightning flash — a soft diffused bluish-white
///    glow from the top sky (a radial gradient, never a harsh
///    full-screen white box), double-blinking every 4–6 s
///    (v4.13) from a fresh cloud pocket each time, so the
///    frosted glass cards catch the lightning glow — and with
///    the thunder clap, fired through [onLightningStrike] at
///    the exact moment the flash starts;
/// 4. [TapRippleLayer] — the Phase 4 tap ripples on the open sky;
/// 5. the app content.
///
/// Nothing here is a flat 2D vector, and nothing is a video: the
/// sky is a gradient + real artwork + soft particle overlays.
/// The gradient is always present, so the background never shows
/// a black screen, even before an overlay asset loads. The
/// overlays are precached once at startup so a mood switch never
/// pops in late.
class LiveAtmosphereBackground extends StatefulWidget {
  const LiveAtmosphereBackground({
    super.key,
    required this.mood,
    required this.theme,
    required this.child,
    this.onLightningStrike,
  });

  final Mood mood;
  final MoodTheme theme;
  final Widget child;

  /// Fired at the exact moment an Udaas lightning flash starts
  /// (v4.12) — the app shell plays the thunder clap through
  /// this, so the thunder lands in perfect sync with the bolt.
  /// Null for every other mood.
  final VoidCallback? onLightningStrike;

  @override
  State<LiveAtmosphereBackground> createState() =>
      _LiveAtmosphereBackgroundState();
}

class _LiveAtmosphereBackgroundState extends State<LiveAtmosphereBackground>
    with TickerProviderStateMixin {
  /// Udaas lightning flash: a 400 ms double-blink driven by a
  /// [TweenSequence], triggered by a timer every 4–6 s (v4.13).
  late final AnimationController _flashController;
  late final Animation<double> _flashAnimation;
  Timer? _flashTimer;
  final math.Random _random = math.Random();

  /// 0..1 horizontal position of the current Udaas lightning
  /// glow, picked fresh on every flash so each flash blooms
  /// from a different cloud pocket.
  double _boltX = 0.5;

  @override
  void initState() {
    super.initState();
    _flashController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 400),
    );
    _flashAnimation = TweenSequence<double>(<TweenSequenceItem<double>>[
      TweenSequenceItem<double>(
        tween: Tween<double>(
          begin: 0.0,
          end: 0.25,
        ).chain(CurveTween(curve: Curves.easeOut)),
        weight: 30,
      ),
      TweenSequenceItem<double>(
        tween: Tween<double>(
          begin: 0.25,
          end: 0.0,
        ).chain(CurveTween(curve: Curves.easeIn)),
        weight: 25,
      ),
      TweenSequenceItem<double>(
        tween: Tween<double>(
          begin: 0.0,
          end: 0.15,
        ).chain(CurveTween(curve: Curves.easeOut)),
        weight: 20,
      ),
      TweenSequenceItem<double>(
        tween: Tween<double>(
          begin: 0.15,
          end: 0.0,
        ).chain(CurveTween(curve: Curves.easeIn)),
        weight: 25,
      ),
    ]).animate(_flashController);

    _scheduleFlash();
    _precacheOverlays();
  }

  /// Precaches every ambient overlay + sprite once, so a mood
  /// switch never pops an image in late. A missing file (fresh
  /// pull before the delivered PNGs are placed) is swallowed —
  /// the layer's errorBuilder already falls back to the mesh +
  /// glows, so the app still runs.
  void _precacheOverlays() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      // v1.13.0: precache at the SAME decode size the layers
      // request (exact screen width x devicePixelRatio — the
      // artwork no longer breathes/scales), so the precache
      // actually hits the image cache instead of decoding every
      // artwork twice at full resolution.
      final int bgDecodeWidth =
          (MediaQuery.sizeOf(context).width *
                  MediaQuery.devicePixelRatioOf(context))
              .round();
      final int branchDecodeWidth =
          ((MediaQuery.sizeOf(context).width * 0.88).clamp(300.0, 430.0) *
                  MediaQuery.devicePixelRatioOf(context))
              .round();
      final int branchDecodeHeight = (branchDecodeWidth * 0.67).round();
      for (final String asset in <String>{
        // v4.13 — the generated photorealistic backgrounds
        // (Khush sunrise + Udaas storm valley artwork).
        'assets/images/bg_khush.webp',
        'assets/images/bg_udaas.webp',
        // v4.13.1 — the generated volcanic storm-valley
        // artwork for Ghussa.
        'assets/images/bg_ghussa.webp',
        // v4.13.4 — the generated twilight fog forest
        // artwork for Pareshan.
        'assets/images/bg_pareshan.webp',
        // v4.13.5 — the generated deep cosmic night artwork
        // for Thaka Hua. The old moon_crescent_3d.png +
        // planet_rings.png overlays are DELETED — the moon
        // and planet live inside the artwork now.
        'assets/images/bg_thaka.webp',
        // v4.13.7 — the generated spring valley artwork for
        // Pur-Sukoon, layered UNDER the sakura branch +
        // petals (those overlays are untouched).
        'assets/images/bg_sukoon.webp',
        'assets/overlays/sakura_branch.png',
        // v4.13.1 — no flames.png, no sprite_ember.png:
        // Ghussa's fire is the generated artwork and the
        // embers are a lightweight particle overlay now.
        'assets/overlays/sprite_petal.png',
      }) {
        final int decodeWidth = asset.contains('sakura_branch')
            ? branchDecodeWidth
            : asset.contains('sprite_petal')
            ? 96
            : bgDecodeWidth;
        // v1.9.1: height bound matches the layer's decode
        // exactly (bg artwork is 9:16), so precache still hits.
        final int decodeHeight = asset.contains('sakura_branch')
            ? branchDecodeHeight
            : asset.contains('sprite_petal')
            ? 87
            : (bgDecodeWidth * 16 / 9).round();
        precacheImage(
          ResizeImage(
            AssetImage(asset),
            width: decodeWidth,
            height: decodeHeight,
          ),
          context,
        ).catchError((_) {});
      }
    });
  }

  @override
  void didUpdateWidget(covariant LiveAtmosphereBackground oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.mood != oldWidget.mood) {
      _scheduleFlash();
    }
  }

  @override
  void dispose() {
    _flashTimer?.cancel();
    _flashController.dispose();
    super.dispose();
  }

  /// Schedules the next Udaas lightning flash (4–6 s out,
  /// v4.13), or cancels the flash when the mood is not Udaas.
  /// The flash itself is the 400 ms double-blink on
  /// [_flashController]. On every flash a fresh glow x is
  /// picked (0.15..0.85, so the glow never hugs the screen
  /// edge) and [onLightningStrike] fires at the exact same
  /// moment — the thunder clap lands in sync with the flash.
  void _scheduleFlash() {
    _flashTimer?.cancel();
    _flashTimer = null;
    if (widget.mood != Mood.udaas) return;
    _flashTimer = Timer(
      Duration(milliseconds: 4000 + _random.nextInt(2000)),
      () {
        if (!mounted || widget.mood != Mood.udaas) return;
        // v1.13.0: no flash/thunder mid-scroll — retry shortly.
        if (scrollActiveNotifier.value) {
          _scheduleFlash();
          return;
        }
        setState(() => _boltX = 0.15 + _random.nextDouble() * 0.7);
        widget.onLightningStrike?.call();
        _flashController.forward(from: 0.0);
        _scheduleFlash();
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    // v1.13.0 lightweight rendering: a STATIC gradient base
    // (600 ms cross-fade on mood change only — no continuously
    // animated mesh shader), static artwork, and lightweight
    // particle overlays that pause the instant scrolling starts.
    return AnimatedContainer(
      duration: const Duration(milliseconds: 600),
      curve: Curves.easeInOut,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: widget.theme.meshColors,
        ),
      ),
      child: Stack(
        children: [
          // The mood's overlay atmosphere, cross-fading over
          // 600 ms on a mood switch. IgnorePointer: it never
          // blocks taps, and it never darkens the screen.
          // PauseOnScroll freezes every ambient ticker while
          // the user scrolls.
          Positioned.fill(
            child: PauseOnScroll(
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 600),
                switchInCurve: Curves.easeInOut,
                switchOutCurve: Curves.easeInOut,
                transitionBuilder: (child, animation) =>
                    FadeTransition(opacity: animation, child: child),
                child: RepaintBoundary(
                  child: AmbientLayer(
                    key: ValueKey<String>(widget.mood.name),
                    mood: widget.mood,
                    theme: widget.theme,
                    // The flash animation drives the orb glow in
                    // [AmbientLayer], in sync with the
                    // screen-wide flash below and the thunder
                    // clap.
                    lightningFlash: _flashAnimation,
                  ),
                ),
              ),
            ),
          ),
          // Udaas lightning flash (v4.13) — a SOFT diffused
          // bluish-white glow from the top sky, not a harsh
          // full-screen white box: a radial gradient fading to
          // nothing, behind the glass cards. It blooms from a
          // fresh cloud pocket on every flash (_boltX) and
          // never fires mid-scroll (see [_scheduleFlash]).
          if (widget.mood == Mood.udaas)
            Positioned.fill(
              child: IgnorePointer(
                child: RepaintBoundary(
                  child: AnimatedBuilder(
                    animation: _flashAnimation,
                    builder: (context, child) {
                      final double a = (_flashAnimation.value * 0.55).clamp(
                        0.0,
                        0.14,
                      );
                      return Container(
                        decoration: BoxDecoration(
                          gradient: RadialGradient(
                            center: Alignment(_boltX * 2 - 1, -0.9),
                            radius: 1.4,
                            colors: <Color>[
                              const Color(0xFFDCE8FF).withValues(alpha: a),
                              const Color(0xFFDCE8FF)
                                  .withValues(alpha: a * 0.35),
                              const Color(0xFFDCE8FF).withValues(alpha: 0.0),
                            ],
                            stops: const <double>[0.0, 0.5, 1.0],
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ),
            ),
          // Tap ripples on the open sky; the content above
          // hit-tests first, so buttons, orbs and the quote
          // keep working exactly as before.
          // v1.15.1 — ripples pause on scroll like every other
          // ambient ticker (the layer also stops its own ticker
          // when no ripple is alive).
          Positioned.fill(
            child: PauseOnScroll(
              child: RepaintBoundary(
                child: TapRippleLayer(mood: widget.mood, theme: widget.theme),
              ),
            ),
          ),
          widget.child,
        ],
      ),
    );
  }
}

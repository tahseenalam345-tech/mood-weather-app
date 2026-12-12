import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mesh_gradient/mesh_gradient.dart';
import 'package:sensors_plus/sensors_plus.dart';

import '../models/mood.dart';
import '../theme/mood_theme.dart';
import 'ambient_layer.dart';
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
/// 1. the animated pastel mesh gradient — the base, morphing over
///    600 ms when the mood changes;
/// 2. [AmbientLayer] — the mood's 3D overlay atmosphere (sunrise
///    artwork, storm-valley artwork + rain, volcanic artwork +
///    lava glow + smoke, cosmic night artwork + starlight,
///    drifting fog, sakura + petals) in a non-interactive [IgnorePointer] layer, with
///    a gentle tilt parallax so the sky has depth;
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
/// sky is a gradient + real 3D overlays + GPU shaders. The mesh
/// gradient is always present, so the background never shows a
/// black screen, even before an overlay asset loads. The overlays
/// are precached once at startup so a mood switch never pops in
/// late.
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
  /// 600 ms colour morph for the mesh, on the same beat as the
  /// hero swap and the ambient cross-fade.
  late final AnimationController _morph;

  /// Mesh colours at the morph start and end. Captured
  /// mid-animation when moods are tapped in quick succession, so
  /// colours never jump.
  late List<Color> _fromColors;
  late List<Color> _toColors;

  /// Device tilt, -1..1 on each axis (0 = upright). Drives the
  /// ambient-layer parallax; zero on devices without an
  /// accelerometer. A [ValueNotifier] so only the ambient layer
  /// rebuilds on tilt, never the whole app content above it.
  final ValueNotifier<Offset> _tiltNotifier =
      ValueNotifier<Offset>(Offset.zero);
  StreamSubscription<AccelerometerEvent>? _tiltSub;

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
    _morph = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 600),
    )..value = 1.0;
    _fromColors = widget.theme.meshColors;
    _toColors = widget.theme.meshColors;

    _flashController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 400),
    );
    _flashAnimation =
        TweenSequence<double>(<TweenSequenceItem<double>>[
      TweenSequenceItem<double>(
        tween: Tween<double>(begin: 0.0, end: 0.25)
            .chain(CurveTween(curve: Curves.easeOut)),
        weight: 30,
      ),
      TweenSequenceItem<double>(
        tween: Tween<double>(begin: 0.25, end: 0.0)
            .chain(CurveTween(curve: Curves.easeIn)),
        weight: 25,
      ),
      TweenSequenceItem<double>(
        tween: Tween<double>(begin: 0.0, end: 0.15)
            .chain(CurveTween(curve: Curves.easeOut)),
        weight: 20,
      ),
      TweenSequenceItem<double>(
        tween: Tween<double>(begin: 0.15, end: 0.0)
            .chain(CurveTween(curve: Curves.easeIn)),
        weight: 25,
      ),
    ]).animate(_flashController);

    _startTilt();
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
      // v1.8.0 perf: precache at the SAME decode size the
      // layers request (screen width x1.1 for backgrounds), so
      // the precache actually hits the image cache instead of
      // decoding every artwork twice at full resolution.
      final int bgDecodeWidth = (MediaQuery.sizeOf(context).width *
              MediaQuery.devicePixelRatioOf(context) *
              1.1)
          .round();
      final int branchDecodeWidth =
          ((MediaQuery.sizeOf(context).width * 0.88).clamp(300.0, 430.0) *
                  MediaQuery.devicePixelRatioOf(context))
              .round();
      final int branchDecodeHeight =
          (branchDecodeWidth * 0.67).round();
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
          ResizeImage(AssetImage(asset),
              width: decodeWidth, height: decodeHeight),
          context,
        ).catchError((_) {});
      }
    });
  }

  @override
  void didUpdateWidget(covariant LiveAtmosphereBackground oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.theme.meshColors != _toColors) {
      final double eased = Curves.easeInOut.transform(_morph.value);
      _fromColors = _lerpColors(_fromColors, _toColors, eased);
      _toColors = widget.theme.meshColors;
      _morph.forward(from: 0.0);
    }
    if (widget.mood != oldWidget.mood) {
      _scheduleFlash();
    }
  }

  @override
  void dispose() {
    _tiltSub?.cancel();
    _tiltNotifier.dispose();
    _flashTimer?.cancel();
    _flashController.dispose();
    _morph.dispose();
    super.dispose();
  }

  static List<Color> _lerpColors(
    List<Color> a,
    List<Color> b,
    double t,
  ) {
    final int n = a.length;
    return List<Color>.generate(
      n,
      (i) => Color.lerp(a[i], b[i], t)!,
    );
  }

  /// Subscribes to the accelerometer for the ambient parallax. Any
  /// failure — no sensor, missing plugin, stream error — leaves
  /// the tilt at zero and the sky stays still.
  ///
  /// Phones only: on web/desktop the sensors method channel has no
  /// implementation, and its fire-and-forget sampling-period call
  /// would surface as an unhandled MissingPluginException that no
  /// try/catch or stream onError can reach. Those platforms simply
  /// get no tilt, which is the graceful fallback.
  void _startTilt() {
    if (defaultTargetPlatform != TargetPlatform.android &&
        defaultTargetPlatform != TargetPlatform.iOS) {
      return;
    }
    try {
      _tiltSub = accelerometerEventStream().listen(
        (AccelerometerEvent event) {
          final Offset next = Offset(
            (event.x / 9.81).clamp(-1.0, 1.0),
            (event.z / 9.81).clamp(-1.0, 1.0),
          );
          // Only notify on a meaningful change, so the ambient
          // layer isn't rebuilt on every sensor sample.
          if ((_tiltNotifier.value - next).distance > 0.02) {
            _tiltNotifier.value = next;
          }
        },
        onError: (_) {
          _tiltSub = null;
        },
        cancelOnError: true,
      );
    } catch (_) {
      _tiltSub = null;
    }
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
        setState(() => _boltX = 0.15 + _random.nextDouble() * 0.7);
        widget.onLightningStrike?.call();
        _flashController.forward(from: 0.0);
        _scheduleFlash();
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _morph,
      builder: (context, child) {
        final double eased = Curves.easeInOut.transform(_morph.value);
        final List<Color> colors =
            _lerpColors(_fromColors, _toColors, eased);
        return AnimatedMeshGradient(
          colors: colors,
          options: AnimatedMeshGradientOptions(
            frequency: 5,
            amplitude: 28,
            speed: 1.5,
          ),
          child: Stack(
            children: [
              // The mood's 3D overlay atmosphere, cross-fading
              // over 600 ms, with a gentle tilt parallax so the
              // sky has depth. IgnorePointer: it never blocks
              // taps, and it never darkens the screen.
              Positioned.fill(
                child: ValueListenableBuilder<Offset>(
                  valueListenable: _tiltNotifier,
                  builder: (context, tilt, child) {
                    return Transform.translate(
                      offset: Offset(tilt.dx * 10, tilt.dy * 10),
                      child: child,
                    );
                  },
                  child: AnimatedSwitcher(
                    duration: const Duration(milliseconds: 600),
                    switchInCurve: Curves.easeInOut,
                    switchOutCurve: Curves.easeInOut,
                    transitionBuilder: (child, animation) =>
                        FadeTransition(opacity: animation, child: child),
                    // v1.8.0 perf: the animated scene repaints
                    // in its own layer, isolated from the static
                    // content above it (and vice versa).
                    child: RepaintBoundary(
                      child: AmbientLayer(
                        key: ValueKey<String>(widget.mood.name),
                      mood: widget.mood,
                      theme: widget.theme,
                      // The flash animation drives the orb glow
                      // in [AmbientLayer], in sync with the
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
              // full-screen white box: a radial gradient fading
              // to nothing, behind the glass cards so they catch
              // the glow through the blur. It blooms from a
              // fresh cloud pocket on every flash (_boltX).
              if (widget.mood == Mood.udaas)
                Positioned.fill(
                  child: IgnorePointer(
                    // v1.9.1 perf: flash repaints in its own
                    // layer, never the scene or foreground.
                    child: RepaintBoundary(
                      child: AnimatedBuilder(
                      animation: _flashAnimation,
                      builder: (context, child) {
                        final double a = (_flashAnimation.value * 0.55)
                            .clamp(0.0, 0.14);
                        return Container(
                          decoration: BoxDecoration(
                            gradient: RadialGradient(
                              center: Alignment(_boltX * 2 - 1, -0.9),
                              radius: 1.4,
                              colors: <Color>[
                                const Color(0xFFDCE8FF)
                                    .withValues(alpha: a),
                                const Color(0xFFDCE8FF)
                                    .withValues(alpha: a * 0.35),
                                const Color(0xFFDCE8FF)
                                    .withValues(alpha: 0.0),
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
              Positioned.fill(
                // v1.9.1 perf: ripples repaint isolated from
                // the scene below and the UI above.
                child: RepaintBoundary(
                  child: TapRippleLayer(
                      mood: widget.mood, theme: widget.theme),
                ),
              ),
              child!,
            ],
          ),
        );
      },
      child: widget.child,
    );
  }
}

import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mesh_gradient/mesh_gradient.dart';
import 'package:sensors_plus/sensors_plus.dart';
import 'package:video_player/video_player.dart';

import '../models/mood.dart';
import '../theme/mood_theme.dart';
import 'ambient_layer.dart';
import 'tap_ripple_layer.dart';

/// Full-screen live video atmosphere (v4).
///
/// Replaces the v3.1 static mesh gradient + static orb PNG
/// background with a REAL animated scene: a full-screen looping
/// .mp4 per mood (royalty-free stock, composited with the mood's
/// 3D hero orb PNG in the hero area), behind the frosted glass UI.
///
/// Layer order, bottom to top:
/// 1. the v3.1 animated mesh gradient — the fallback when a
///    mood's video file is missing (a fresh pull before the
///    delivered MP4s are placed), and the underlay the video
///    cross-fades over;
/// 2. the live video (muted, looping, `BoxFit.cover`) — the
///    active mood's scene, cross-fading over 800 ms on mood
///    change, with a gentle tilt parallax;
/// 3. [AmbientLayer] — the mood's real Lottie animation, only
///    where it complements the video (Thaka Hua moon, Pareshan
///    fog, Pur-Sukoon pollen); the other moods' videos already
///    carry their weather;
/// 4. the Udaas lightning flash — a subtle periodic white/blue
///    screen-wide flash (0.0 → 0.25 → 0.0, double-blink) so the
///    frosted glass cards catch the lightning glow;
/// 5. [TapRippleLayer] — the Phase 4 tap ripples on the open sky;
/// 6. the app content.
///
/// The video is NOT pushed to GitHub (binary MP4s): on a fresh
/// pull the asset is missing, `initialize()` fails, and the
/// background falls back to the mesh gradient + hero orb PNG —
/// never a crash, never a black screen. Videos are preloaded in
/// the background after the active one is ready, so a mood tap
/// cross-fades instantly. Only the active video plays; the others
/// are paused, so a single decoder runs at a time.
class LiveAtmosphereBackground extends StatefulWidget {
  const LiveAtmosphereBackground({
    super.key,
    required this.mood,
    required this.theme,
    required this.child,
  });

  final Mood mood;
  final MoodTheme theme;
  final Widget child;

  @override
  State<LiveAtmosphereBackground> createState() =>
      _LiveAtmosphereBackgroundState();
}

class _LiveAtmosphereBackgroundState extends State<LiveAtmosphereBackground>
    with TickerProviderStateMixin {
  /// 600 ms colour morph for the fallback mesh, on the same beat
  /// as the hero swap and the ambient cross-fade.
  late final AnimationController _morph;

  /// Mesh colours at the morph start and end. Captured
  /// mid-animation when moods are tapped in quick succession, so
  /// colours never jump.
  late List<Color> _fromColors;
  late List<Color> _toColors;

  /// Video controllers, one per mood, created lazily and cached.
  final Map<Mood, VideoPlayerController> _controllers = {};

  /// Moods whose video asset failed to load (missing file, or no
  /// video implementation on this platform) — mesh fallback.
  final Set<Mood> _unavailable = {};

  /// Moods whose video is currently initializing (no duplicates).
  final Set<Mood> _initializing = {};

  /// The mood whose video is on screen.
  late Mood _activeMood;

  /// Guard so the background preload runs only once at a time.
  bool _preloading = false;

  /// Timer for the delayed background preload (cancelled in
  /// dispose, so it never outlives the widget — a pending timer
  /// would fail the widget-test harness invariant).
  Timer? _preloadTimer;

  /// Device tilt, -1..1 on each axis (0 = upright). Drives the
  /// video parallax; zero on devices without an accelerometer.
  /// A [ValueNotifier] so only the video layer rebuilds on tilt,
  /// never the whole app content above it.
  final ValueNotifier<Offset> _tiltNotifier =
      ValueNotifier<Offset>(Offset.zero);
  StreamSubscription<AccelerometerEvent>? _tiltSub;

  /// Udaas lightning flash: a 400 ms double-blink driven by a
  /// [TweenSequence], triggered by a timer every 4–11 s.
  late final AnimationController _flashController;
  late final Animation<double> _flashAnimation;
  Timer? _flashTimer;
  final math.Random _random = math.Random();

  /// Moods whose Lottie still complements the video. The other
  /// moods' videos already carry their weather (Khush sunlight,
  /// Udaas rain, Ghussa fire), so their Lottie would only double
  /// it. Thaka Hua's starry video has no moon, Pareshan's mist
  /// gains drifting fog, Pur-Sukoon's roses gain pollen.
  static const Set<Mood> _lottieMoods = <Mood>{
    Mood.thakaHua,
    Mood.pareshan,
    Mood.purSukoon,
  };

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

    _activeMood = widget.mood;
    // Load the active mood's video now; preload the rest in the
    // background a moment later, so a mood tap cross-fades
    // instantly instead of waiting for a decode.
    unawaited(_ensureVideo(_activeMood));
    _preloadTimer = Timer(const Duration(seconds: 1), () {
      if (mounted) unawaited(_preloadOthers());
    });
    _startTilt();
    _scheduleFlash();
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
    if (widget.mood != _activeMood) {
      _switchMood(_activeMood, widget.mood);
    }
  }

  @override
  void dispose() {
    _tiltSub?.cancel();
    _tiltNotifier.dispose();
    _preloadTimer?.cancel();
    _flashTimer?.cancel();
    _flashController.dispose();
    _morph.dispose();
    for (final VideoPlayerController controller in _controllers.values) {
      unawaited(controller.dispose());
    }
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

  /// Loads (and starts, when it is the mood on screen) the video
  /// for [mood]. A missing asset or a platform without a video
  /// implementation fails here — caught, marked unavailable, and
  /// the mesh fallback shows instead. Never throws.
  Future<void> _ensureVideo(Mood mood) async {
    if (_controllers.containsKey(mood) ||
        _unavailable.contains(mood) ||
        _initializing.contains(mood)) {
      return;
    }
    _initializing.add(mood);
    final VideoPlayerController controller =
        VideoPlayerController.asset(mood.videoAsset);
    try {
      await controller.initialize();
      await controller.setLooping(true);
      await controller.setVolume(0.0);
      if (!mounted) {
        await controller.dispose();
        return;
      }
      _initializing.remove(mood);
      _controllers[mood] = controller;
      if (mood == _activeMood) {
        await controller.play();
      }
      setState(() {});
    } catch (_) {
      _initializing.remove(mood);
      _unavailable.add(mood);
      try {
        await controller.dispose();
      } catch (_) {
        // The controller never initialized; nothing to release.
      }
      if (mounted) setState(() {});
    }
  }

  /// Preloads the other moods' videos in the background, one at a
  /// time, so a mood tap cross-fades instantly. Skips the active
  /// mood (already loading) and any mood that failed.
  Future<void> _preloadOthers() async {
    if (_preloading) return;
    _preloading = true;
    for (final Mood mood in Mood.values) {
      if (!mounted) break;
      if (mood == _activeMood) continue;
      await _ensureVideo(mood);
    }
    _preloading = false;
  }

  /// Switches the on-screen video to [to]. Plays it as soon as it
  /// is ready; the outgoing video keeps playing through the 800 ms
  /// cross-fade, then pauses so only one decoder runs.
  void _switchMood(Mood from, Mood to) {
    _activeMood = to;
    final VideoPlayerController? next = _controllers[to];
    if (next != null) {
      unawaited(next.play());
    } else {
      unawaited(_ensureVideo(to));
    }
    final VideoPlayerController? prev = _controllers[from];
    if (prev != null) {
      Future<void>.delayed(const Duration(milliseconds: 900), () {
        if (!mounted) return;
        if (_activeMood != from) {
          unawaited(prev.pause());
        }
      });
    }
    _scheduleFlash();
  }

  /// Subscribes to the accelerometer for the video parallax. Any
  /// failure — no sensor, missing plugin, stream error — leaves
  /// the tilt at zero and the video stays still.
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
          // Only notify on a meaningful change, so the video layer
          // isn't rebuilt on every sensor sample.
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

  /// Schedules the next Udaas lightning flash (4–11 s out), or
  /// cancels the flash when the mood is not Udaas. The flash
  /// itself is the 400 ms double-blink on [_flashController].
  void _scheduleFlash() {
    _flashTimer?.cancel();
    _flashTimer = null;
    if (widget.mood != Mood.udaas) return;
    _flashTimer = Timer(
      Duration(milliseconds: 4000 + _random.nextInt(7000)),
      () {
        if (!mounted || widget.mood != Mood.udaas) return;
        _flashController.forward(from: 0.0);
        _scheduleFlash();
      },
    );
  }

  /// The active mood's video, or an empty box when its file is
  /// missing / still loading (the mesh fallback shows through).
  /// `SizedBox.expand` + `FittedBox` cover, so the scene fills
  /// the screen edge-to-edge; the 1.08 scale gives the tilt
  /// parallax room to pan without revealing edges.
  Widget _videoChild() {
    final VideoPlayerController? controller = _controllers[_activeMood];
    if (controller == null || !controller.value.isInitialized) {
      return const SizedBox.shrink(key: ValueKey<String>('no-video'));
    }
    final Size size = controller.value.size;
    return ClipRect(
      key: ValueKey<Mood>(_activeMood),
      child: ValueListenableBuilder<Offset>(
        valueListenable: _tiltNotifier,
        builder: (context, tilt, child) {
          return Transform.scale(
            scale: 1.08,
            child: Transform.translate(
              offset: Offset(tilt.dx * 12, tilt.dy * 12),
              child: child,
            ),
          );
        },
        child: SizedBox.expand(
          child: FittedBox(
            fit: BoxFit.cover,
            child: SizedBox(
              width: size.width,
              height: size.height,
              child: VideoPlayer(controller),
            ),
          ),
        ),
      ),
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
              // The live video scene, cross-fading over 800 ms.
              // When its file is missing the child is empty and
              // the mesh gradient underneath shows instead.
              Positioned.fill(
                child: AnimatedSwitcher(
                  duration: const Duration(milliseconds: 800),
                  switchInCurve: Curves.easeInOut,
                  switchOutCurve: Curves.easeInOut,
                  transitionBuilder: (child, animation) =>
                      FadeTransition(opacity: animation, child: child),
                  child: _videoChild(),
                ),
              ),
              // Real ambient animation where it complements the
              // video (moon, fog, pollen) — cross-fading in/out.
              Positioned.fill(
                child: AnimatedSwitcher(
                  duration: const Duration(milliseconds: 600),
                  switchInCurve: Curves.easeInOut,
                  switchOutCurve: Curves.easeInOut,
                  transitionBuilder: (child, animation) =>
                      FadeTransition(opacity: animation, child: child),
                  child: _lottieMoods.contains(widget.mood)
                      ? AmbientLayer(
                          mood: widget.mood, theme: widget.theme)
                      : const SizedBox.shrink(),
                ),
              ),
              // Udaas lightning flash, behind the glass cards so
              // they catch the glow through the blur.
              if (widget.mood == Mood.udaas)
                Positioned.fill(
                  child: IgnorePointer(
                    child: AnimatedBuilder(
                      animation: _flashAnimation,
                      builder: (context, child) {
                        return Container(
                          color: const Color(0xFFDCE8FF)
                              .withValues(alpha: _flashAnimation.value),
                        );
                      },
                    ),
                  ),
                ),
              // Tap ripples on the open sky; the content above
              // hit-tests first, so buttons, orbs and the quote
              // keep working exactly as before.
              Positioned.fill(
                child: TapRippleLayer(
                    mood: widget.mood, theme: widget.theme),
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

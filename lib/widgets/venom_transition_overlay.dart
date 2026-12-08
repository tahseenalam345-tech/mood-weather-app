import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

/// Full-screen Venom-style organic liquid takeover transition (v5).
///
/// Driven by `shaders/venom_transition.frag`: aggressive fbm liquid
/// tendrils shoot outward from [origin] (normalized `0..1` screen
/// coordinates) over `900ms`, rendering a thick glossy rim in
/// [moodColor] with white specular highlights (`pow(rim, 3.0)`),
/// dissolving [oldScreen] and revealing the new mood's background,
/// weather atmosphere, and hero liquid orb underneath.
///
/// If [program] failed to compile (e.g. older emulators), gracefully
/// falls back to a smooth cross-fade of [oldScreen].
class VenomTransitionOverlay extends StatefulWidget {
  const VenomTransitionOverlay({
    super.key,
    required this.progress,
    required this.origin,
    required this.moodColor,
    required this.oldScreen,
    required this.program,
  });

  /// Shared loader for `shaders/venom_transition.frag`. Returns `null`
  /// if runtime shaders are unavailable on the device.
  static Future<ui.FragmentProgram?> loadProgram() {
    return _sharedProgramFuture ??=
        ui.FragmentProgram.fromAsset('shaders/venom_transition.frag')
            .then<ui.FragmentProgram?>((p) => p)
            .catchError((Object _) => null);
  }

  static Future<ui.FragmentProgram?>? _sharedProgramFuture;

  final Animation<double> progress;
  final Offset origin;
  final Color moodColor;
  final ui.Image? oldScreen;
  final ui.FragmentProgram? program;

  @override
  State<VenomTransitionOverlay> createState() => _VenomTransitionOverlayState();
}

class _VenomTransitionOverlayState extends State<VenomTransitionOverlay> {
  ui.FragmentShader? _shader;
  ui.Image? _dummyPixel;

  @override
  void initState() {
    super.initState();
    _syncShader();
  }

  @override
  void didUpdateWidget(covariant VenomTransitionOverlay oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.program != oldWidget.program) {
      _syncShader();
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

  ui.Image _ensureDummyPixel() {
    if (_dummyPixel != null) return _dummyPixel!;
    final ui.PictureRecorder recorder = ui.PictureRecorder();
    final Canvas canvas = Canvas(recorder);
    canvas.drawRect(
      const Rect.fromLTWH(0, 0, 1, 1),
      Paint()..color = const Color(0x00000000),
    );
    final ui.Picture picture = recorder.endRecording();
    final ui.Image img = picture.toImageSync(1, 1);
    picture.dispose();
    _dummyPixel = img;
    return img;
  }

  @override
  void dispose() {
    _shader?.dispose();
    _shader = null;
    _dummyPixel?.dispose();
    _dummyPixel = null;
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ui.FragmentShader? shader = _shader;

    if (shader != null) {
      final ui.Image texture = widget.oldScreen ?? _ensureDummyPixel();
      return CustomPaint(
        painter: _VenomShaderPainter(
          shader: shader,
          progress: widget.progress,
          origin: widget.origin,
          moodColor: widget.moodColor,
          oldScreen: texture,
          hasOldScreen: widget.oldScreen != null,
        ),
        child: const SizedBox.expand(),
      );
    }

    // Smooth cross-fade fallback when FragmentProgram is unavailable.
    return AnimatedBuilder(
      animation: widget.progress,
      builder: (context, child) {
        final double fadeOut = (1.0 - widget.progress.value).clamp(0.0, 1.0);
        if (widget.oldScreen != null) {
          return Opacity(
            opacity: fadeOut,
            child: RawImage(
              image: widget.oldScreen,
              fit: BoxFit.fill,
            ),
          );
        }
        return Container(
          color: widget.moodColor.withValues(alpha: 0.22 * fadeOut),
        );
      },
    );
  }
}

class _VenomShaderPainter extends CustomPainter {
  _VenomShaderPainter({
    required this.shader,
    required this.progress,
    required this.origin,
    required this.moodColor,
    required this.oldScreen,
    required this.hasOldScreen,
  }) : super(repaint: progress);

  final ui.FragmentShader shader;
  final Animation<double> progress;
  final Offset origin;
  final Color moodColor;
  final ui.Image oldScreen;
  final bool hasOldScreen;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final double t = progress.value.clamp(0.0, 1.0);
    if (t >= 1.0) return;

    shader
      ..setFloat(0, size.width)
      ..setFloat(1, size.height)
      ..setFloat(2, t)
      ..setFloat(3, origin.dx)
      ..setFloat(4, origin.dy)
      ..setFloat(5, moodColor.r)
      ..setFloat(6, moodColor.g)
      ..setFloat(7, moodColor.b)
      ..setFloat(8, hasOldScreen ? 1.0 : 0.0)
      ..setImageSampler(0, oldScreen);

    final Paint paint = Paint()..shader = shader;
    canvas.drawRect(Offset.zero & size, paint);
  }

  @override
  bool shouldRepaint(covariant _VenomShaderPainter oldDelegate) {
    return oldDelegate.shader != shader ||
        oldDelegate.origin != origin ||
        oldDelegate.moodColor != moodColor ||
        oldDelegate.oldScreen != oldScreen ||
        oldDelegate.hasOldScreen != hasOldScreen;
  }
}

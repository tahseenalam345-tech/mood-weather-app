import 'dart:async';
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

/// Golden Misty Meadow Sunrise for Khush (v4.11 — full scene
/// replacement, the v4.10.1 mountain scene is gone).
///
/// Paints `shaders/khush_sunrise.frag` full-screen — a slate-blue
/// dawn sky with drifting golden-rimmed clouds, a small luminous
/// white-gold sun with a pulsing golden bloom and diagonal god
/// rays, a low hazy ridge submerged in thick drifting golden
/// valley mist, a rolling golden-olive meadow slope with 3–4
/// swaying pine/deciduous silhouettes, and tiny distant birds —
/// behind the center liquid orb whenever Khush is active.
///
/// The fragment program is loaded once and cached. If it cannot
/// load (a fresh pull before `flutter pub get`, a platform whose
/// shader pipeline cannot compile it, or the widget-test bundle),
/// the widget renders nothing at all: the dawn mesh gradient
/// underneath still shows, so the app never crashes and never
/// shows a black screen. [time] is 0..1 of the 60 s ambient
/// clock; it is converted to seconds for the shader's `uTime`
/// uniform.
class KhushSunrise extends StatefulWidget {
  const KhushSunrise({super.key, required this.time});

  /// 0..1 of the 60 s ambient clock.
  final double time;

  @override
  State<KhushSunrise> createState() => _KhushSunriseState();
}

class _KhushSunriseState extends State<KhushSunrise> {
  static ui.FragmentProgram? _program;
  static bool _failed = false;

  @override
  void initState() {
    super.initState();
    if (_program == null && !_failed) {
      unawaited(
        ui.FragmentProgram.fromAsset('shaders/khush_sunrise.frag').then(
          (program) {
            _program = program;
            if (mounted) setState(() {});
          },
          onError: (_) {
            // No shader on this platform / bundle — the dawn
            // mesh gradient fallback stays visible instead.
            _failed = true;
          },
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final ui.FragmentProgram? program = _program;
    if (program == null) return const SizedBox.shrink();
    return CustomPaint(
      painter: _KhushSunrisePainter(
        program: program,
        // The ambient clock is 60 s per cycle.
        timeSeconds: widget.time * 60.0,
      ),
      size: Size.infinite,
    );
  }
}

/// Paints one frame of the sunrise shader. The uniforms are set in
/// declaration order: `uSize` (vec2, logical pixels —
///
/// `FlutterFragCoord()` is in the same logical space, so uv spans
/// 0..1) then `uTime` (float, seconds).
class _KhushSunrisePainter extends CustomPainter {
  _KhushSunrisePainter({required this.program, required this.timeSeconds});

  final ui.FragmentProgram program;
  final double timeSeconds;

  @override
  void paint(Canvas canvas, Size size) {
    final ui.FragmentShader shader = program.fragmentShader();
    shader.setFloat(0, size.width);
    shader.setFloat(1, size.height);
    shader.setFloat(2, timeSeconds);
    canvas.drawRect(
      Rect.fromLTWH(0, 0, size.width, size.height),
      Paint()..shader = shader,
    );
    shader.dispose();
  }

  @override
  bool shouldRepaint(covariant _KhushSunrisePainter oldDelegate) =>
      oldDelegate.timeSeconds != timeSeconds ||
      oldDelegate.program != program;
}

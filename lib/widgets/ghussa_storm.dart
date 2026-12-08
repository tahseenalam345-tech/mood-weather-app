import 'dart:async';
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

/// Real-time GPU volcanic storm for Ghussa (v4.5).
///
/// Paints `shaders/ghussa_storm.frag` full-screen — a dark
/// crimson-charcoal storm sky with fast diagonal wind and smoke,
/// a volumetric molten fire glow rising from the bottom edge, and
/// procedural golden-orange embers whipping upward — behind the
/// center liquid orb whenever Ghussa is active.
///
/// The fragment program is loaded once and cached. If it cannot
/// load (a fresh pull before `flutter pub get`, a platform whose
/// shader pipeline cannot compile it, or the widget-test bundle),
/// the widget renders nothing at all: the Ghussa dark mesh
/// gradient underneath still shows, so the app never crashes
/// and never shows a black screen. [time] is 0..1 of the 60 s
/// ambient clock; it is converted to seconds for the shader's
/// `uTime` uniform.
class GhussaStorm extends StatefulWidget {
  const GhussaStorm({super.key, required this.time});

  /// 0..1 of the 60 s ambient clock.
  final double time;

  @override
  State<GhussaStorm> createState() => _GhussaStormState();
}

class _GhussaStormState extends State<GhussaStorm> {
  static ui.FragmentProgram? _program;
  static bool _failed = false;

  @override
  void initState() {
    super.initState();
    if (_program == null && !_failed) {
      unawaited(
        ui.FragmentProgram.fromAsset('shaders/ghussa_storm.frag').then(
          (program) {
            _program = program;
            if (mounted) setState(() {});
          },
          onError: (_) {
            // No shader on this platform / bundle — the dark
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
      painter: _GhussaStormPainter(
        program: program,
        // The ambient clock is 60 s per cycle.
        timeSeconds: widget.time * 60.0,
      ),
      size: Size.infinite,
    );
  }
}

/// Paints one frame of the storm shader. The uniforms are set in
/// declaration order: `uSize` (vec2, logical pixels —
///
/// `FlutterFragCoord()` is in the same logical space, so uv spans
/// 0..1) then `uTime` (float, seconds).
class _GhussaStormPainter extends CustomPainter {
  _GhussaStormPainter({required this.program, required this.timeSeconds});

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
  bool shouldRepaint(covariant _GhussaStormPainter oldDelegate) =>
      oldDelegate.timeSeconds != timeSeconds ||
      oldDelegate.program != program;
}

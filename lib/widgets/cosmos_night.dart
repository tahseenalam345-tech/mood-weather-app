import 'dart:async';
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

/// Real-time GPU deep universe for Thaka Hua (v4.4).
///
/// Paints `shaders/cosmos_night.frag` full-screen — a deep
/// obsidian cosmos with drifting nebula dust, a 3-layer procedural
/// starfield and a periodic shooting star — behind the center
/// liquid orb whenever Thaka Hua is active.
///
/// The fragment program is loaded once and cached. If it cannot
/// load (a fresh pull before `flutter pub get`, a platform whose
/// shader pipeline cannot compile it, or the widget-test bundle),
/// the widget renders nothing at all: the Thaka mesh gradient +
/// moon + planet underneath still show, so the app never crashes
/// and never shows a black screen. [time] is 0..1 of the 60 s
/// ambient clock; it is converted to seconds for the shader's
/// `uTime` uniform.
class CosmosNight extends StatefulWidget {
  const CosmosNight({super.key, required this.time});

  /// 0..1 of the 60 s ambient clock.
  final double time;

  @override
  State<CosmosNight> createState() => _CosmosNightState();
}

class _CosmosNightState extends State<CosmosNight> {
  static ui.FragmentProgram? _program;
  static bool _failed = false;

  @override
  void initState() {
    super.initState();
    if (_program == null && !_failed) {
      unawaited(
        ui.FragmentProgram.fromAsset('shaders/cosmos_night.frag').then(
          (program) {
            _program = program;
            if (mounted) setState(() {});
          },
          onError: (_) {
            // No shader on this platform / bundle — the mesh
            // gradient fallback stays visible instead.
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
      painter: _CosmosPainter(
        program: program,
        // The ambient clock is 60 s per cycle.
        timeSeconds: widget.time * 60.0,
      ),
      size: Size.infinite,
    );
  }
}

/// Paints one frame of the cosmos shader. The uniforms are set in
/// declaration order: `uSize` (vec2, logical pixels —
///
/// `FlutterFragCoord()` is in the same logical space, so uv spans
/// 0..1) then `uTime` (float, seconds).
class _CosmosPainter extends CustomPainter {
  _CosmosPainter({required this.program, required this.timeSeconds});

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
  bool shouldRepaint(covariant _CosmosPainter oldDelegate) =>
      oldDelegate.timeSeconds != timeSeconds ||
      oldDelegate.program != program;
}

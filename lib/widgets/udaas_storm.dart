import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

/// The Udaas storm valley (v4.12): a dramatic, dark, brooding
/// stormy mountain valley rendered 100% procedurally in
/// real-time by [shaders/udaas_storm.frag] — turbulent dark
/// cumulonimbus clouds with internal lightning, rain pouring
/// strictly from inside the clouds, a misty pine valley, and a
/// winding stream with raindrop splash ripples below.
///
/// Mirrors the GhussaStorm / KhushSunrise pattern: the fragment
/// program is loaded once and cached statically, the painter
/// repaints every frame with the current uniforms, and the
/// widget renders nothing if the shader fails to load — so the
/// dark storm mesh gradient underneath still shows and the
/// screen never goes black.
///
/// [flash] is the Dart lightning envelope (0..0.25, the 400 ms
/// double-blink driven by LiveAtmosphereBackground, fired in
/// sync with the thunder clap), and [boltX] is the bolt's x
/// position for this strike (0..1, so every strike tears
/// through a different cloud pocket).
class UdaasStorm extends StatefulWidget {
  const UdaasStorm({
    super.key,
    required this.time,
    required this.flash,
    required this.boltX,
  });

  /// 0..1 of the 60 s ambient clock.
  final double time;

  /// 0..0.25 lightning envelope (double-blink).
  final double flash;

  /// 0..1 bolt x position for this strike.
  final double boltX;

  @override
  State<UdaasStorm> createState() => _UdaasStormState();
}

class _UdaasStormState extends State<UdaasStorm> {
  static ui.FragmentProgram? _program;
  static bool _loadAttempted = false;

  @override
  void initState() {
    super.initState();
    _loadProgram();
  }

  Future<void> _loadProgram() async {
    if (_loadAttempted) return;
    _loadAttempted = true;
    try {
      _program = await ui.FragmentProgram.fromAsset(
        'shaders/udaas_storm.frag',
      );
    } catch (_) {
      // Shader failed to load — the widget renders nothing and
      // the fallback mesh gradient shows instead.
      _program = null;
    }
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final program = _program;
    if (program == null) return const SizedBox.expand();
    return CustomPaint(
      painter: _UdaasStormPainter(
        program: program,
        // 60 s ambient clock.
        timeSeconds: widget.time * 60,
        flash: widget.flash,
        boltX: widget.boltX,
      ),
      size: Size.infinite,
    );
  }
}

class _UdaasStormPainter extends CustomPainter {
  _UdaasStormPainter({
    required this.program,
    required this.timeSeconds,
    required this.flash,
    required this.boltX,
  });

  final ui.FragmentProgram program;
  final double timeSeconds;
  final double flash;
  final double boltX;

  @override
  void paint(Canvas canvas, Size size) {
    final shader = program.fragmentShader();
    shader.setFloat(0, size.width);
    shader.setFloat(1, size.height);
    shader.setFloat(2, timeSeconds);
    shader.setFloat(3, flash);
    shader.setFloat(4, boltX);
    canvas.drawRect(
      Offset.zero & size,
      Paint()..shader = shader,
    );
  }

  @override
  bool shouldRepaint(covariant _UdaasStormPainter oldDelegate) {
    return oldDelegate.timeSeconds != timeSeconds ||
        oldDelegate.flash != flash ||
        oldDelegate.boltX != boltX;
  }
}

import 'package:material_ui/material_ui.dart';
import 'package:mesh_gradient/mesh_gradient.dart';

import '../models/mood.dart';
import '../theme/mood_theme.dart';
import 'ambient_layer.dart';
import 'weather_canvas.dart';

/// Full-screen liquid background (v3.1 — dynamic mood theming).
///
/// The base is an animated multi-point mesh gradient whose FOUR
/// colours come from the active [MoodTheme] — warm peach for Khush,
/// misty blue for Udaas, coral for Ghussa, twilight indigo for
/// Thaka Hua, violet for Pareshan, pastel rose for Pur-Sukoon.
/// When the mood changes the whole screen animates over 600 ms:
/// the mesh colours cross-fade (lerped on a 600 ms controller),
/// the ambient Lottie cross-fades, and the hero swaps to the
/// mood's 3D liquid variation.
///
/// Layer order, bottom to top:
/// 1. the animated mesh gradient (colours morph, points drift);
/// 2. [AmbientLayer] — the mood's real Lottie animation + soft
///    radial glow, in an [IgnorePointer] layer;
/// 3. [WeatherCanvas] — soft particles (rain, embers, stars, fog,
///    pollen) plus the tap ripples; taps on the open sky reach its
///    detector because the content above hit-tests first;
/// 4. the app content.
class LiquidBackground extends StatefulWidget {
  const LiquidBackground({
    super.key,
    required this.mood,
    required this.theme,
    required this.child,
  });

  final Mood mood;
  final MoodTheme theme;
  final Widget child;

  @override
  State<LiquidBackground> createState() => _LiquidBackgroundState();
}

class _LiquidBackgroundState extends State<LiquidBackground>
    with SingleTickerProviderStateMixin {
  /// 600 ms colour morph, on the same beat as the hero swap and
  /// the ambient cross-fade.
  late final AnimationController _morph;

  /// Mesh colours at the morph start and end. Captured
  /// mid-animation when moods are tapped in quick succession, so
  /// colours never jump.
  late List<Color> _fromColors;
  late List<Color> _toColors;

  @override
  void initState() {
    super.initState();
    _morph = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 600),
    )..value = 1.0;
    _fromColors = widget.theme.meshColors;
    _toColors = widget.theme.meshColors;
  }

  @override
  void didUpdateWidget(covariant LiquidBackground oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.theme.meshColors != _toColors) {
      final double eased = Curves.easeInOut.transform(_morph.value);
      _fromColors = _lerpColors(_fromColors, _toColors, eased);
      _toColors = widget.theme.meshColors;
      _morph.forward(from: 0.0);
    }
  }

  @override
  void dispose() {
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
              // Real ambient animation + soft glow (non-interactive).
              Positioned.fill(
                child: AmbientLayer(mood: widget.mood, theme: widget.theme),
              ),
              // Soft particles + tap ripples; the content above
              // hit-tests first, so buttons, orbs and the quote
              // keep working exactly as before.
              Positioned.fill(
                child: WeatherCanvas(mood: widget.mood, theme: widget.theme),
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

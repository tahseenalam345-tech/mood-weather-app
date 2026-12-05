import 'package:material_ui/material_ui.dart';
import 'package:mesh_gradient/mesh_gradient.dart';

import '../models/mood.dart';
import '../theme/mood_theme.dart';
import 'weather_canvas.dart';

/// Full-screen liquid background (v3 — the reference mesh).
///
/// The base is an animated multi-point mesh gradient blending the
/// exact colours from the reference image: soft peach #F7C5A8, warm
/// cream #FDE4D2, dusty rose #D9A7C7 and muted lavender #9E8FB2.
/// The mesh points drift slowly, so the background feels alive
/// without ever changing colour — the mood shows through the orb
/// PNGs, the weather particles and the accents instead. The animated
/// weather (rain, sun, stars, …) is painted by [WeatherCanvas]
/// between the mesh and the content, and cross-fades on the same
/// 900 ms beat as the mood change. The canvas also handles taps on
/// the open sky (Phase 4 ripples); interactive content above
/// hit-tests first, so buttons, orbs and the quote keep working
/// exactly as before.
class LiquidBackground extends StatelessWidget {
  const LiquidBackground({
    super.key,
    required this.mood,
    required this.theme,
    required this.child,
  });

  final Mood mood;
  final MoodTheme theme;
  final Widget child;

  /// The four mesh colours from the reference image (v3 spec).
  static const List<Color> meshColors = [
    Color(0xFFF7C5A8), // soft peach
    Color(0xFFFDE4D2), // warm cream
    Color(0xFFD9A7C7), // dusty rose
    Color(0xFF9E8FB2), // muted lavender
  ];

  @override
  Widget build(BuildContext context) {
    return AnimatedMeshGradient(
      colors: meshColors,
      options: AnimatedMeshGradientOptions(
        frequency: 5,
        amplitude: 28,
        speed: 1.5,
      ),
      child: Stack(
        children: [
          // Animated weather particles; taps on the open sky spawn a
          // ripple (Phase 4), while the content above stays fully
          // interactive — it hit-tests first.
          Positioned.fill(
            child: WeatherCanvas(mood: mood, theme: theme),
          ),
          child,
        ],
      ),
    );
  }
}

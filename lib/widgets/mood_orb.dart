import 'package:flutter_animate/flutter_animate.dart';
import 'package:material_ui/material_ui.dart';

import '../models/mood.dart';
import '../theme/app_fonts.dart';
import '../theme/mood_theme.dart';

/// Glossy 3D mood orb (v3 — real PNG asset).
///
/// Each orb is a genuine 3D render (`assets/images/orb_<mood>.webp`):
/// a glossy glass sphere in the mood's colour with a minimalist
/// white icon inside — no more CustomPainter spheres or standard
/// icons. The selected orb glows and grows slightly, and every orb
/// floats gently (flutter_animate, staggered by position). Tapping
/// it switches the whole screen theme. When the PNG is missing (a
/// fresh pull before the delivered files are placed), [errorBuilder]
/// shows a gradient orb with the mood icon instead, so the app
/// still runs.
class MoodOrb extends StatelessWidget {
  const MoodOrb({
    super.key,
    required this.mood,
    required this.screenTheme,
    required this.selected,
    required this.onTap,
    this.floatDelay = Duration.zero,
    this.size = 70,
  });

  final Mood mood;
  final MoodTheme screenTheme;
  final bool selected;
  final VoidCallback onTap;

  /// Stagger for the floating animation (set by the grid position).
  final Duration floatDelay;

  /// Responsive orb diameter from Home's LayoutBuilder
  /// (v1.14.0). Defaults to the original 70 px design size.
  final double size;

  /// Asset path for one mood's 3D orb PNG.
  static String assetFor(Mood mood) {
    switch (mood) {
      case Mood.khush:
        return 'assets/images/orb_khush.webp';
      case Mood.udaas:
        return 'assets/images/orb_udaas.webp';
      case Mood.ghussa:
        return 'assets/images/orb_ghussa.webp';
      case Mood.thakaHua:
        return 'assets/images/orb_thaka.webp';
      case Mood.pareshan:
        return 'assets/images/orb_pareshan.webp';
      case Mood.purSukoon:
        return 'assets/images/orb_sukoon.webp';
    }
  }

  @override
  Widget build(BuildContext context) {
    final MoodTheme orbTheme = MoodTheme.byMood[mood]!;

    return GestureDetector(
      onTap: onTap,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          AnimatedScale(
                scale: selected ? 1.12 : 1.0,
                duration: const Duration(milliseconds: 250),
                curve: Curves.easeOutBack,
                // v1.8.0 perf: cached layer — the float/scale
                // transforms composite instead of repainting.
                child: RepaintBoundary(
                  child: Container(
                    // v1.14.0 — diameter follows the grid cell
                    // width (61 px at 320 wide, 70 px at 360,
                    // capped at 76 px on large phones).
                    width: size,
                    height: size,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      boxShadow: [
                        if (selected)
                          BoxShadow(
                            color: orbTheme.orbGlow.withValues(alpha: 0.9),
                            blurRadius: 28,
                            spreadRadius: 4,
                          )
                        else
                          // Soft drop shadow in the orb's own glow colour
                          // (25% opacity, per the v3 spec).
                          BoxShadow(
                            color: orbTheme.orbGlow.withValues(alpha: 0.25),
                            blurRadius: 16,
                            offset: const Offset(0, 6),
                          ),
                      ],
                    ),
                    child: Image.asset(
                      MoodOrb.assetFor(mood),
                      width: size,
                      height: size,
                      fit: BoxFit.contain,
                      // v1.8.0 perf: decode at exact display size
                      // (diameter x device pixel ratio) — same
                      // pixels on screen, far less memory work.
                      cacheWidth:
                          (size * MediaQuery.devicePixelRatioOf(context))
                              .round(),
                      cacheHeight:
                          (size * MediaQuery.devicePixelRatioOf(context))
                              .round(),
                      filterQuality: FilterQuality.medium,
                      errorBuilder: (context, error, stackTrace) =>
                          _FallbackOrb(
                            mood: mood,
                            orbTheme: orbTheme,
                            size: size,
                          ),
                    ),
                  ),
                ),
              )
              .animate(onPlay: (controller) => controller.repeat(reverse: true))
              .moveY(
                begin: 0,
                end: -5,
                duration: 2600.ms,
                delay: floatDelay,
                curve: Curves.easeInOut,
              ),
          const SizedBox(height: 6),
          // Single-line label (v4.5): the orb grid cells are
          // 101–111 px wide, and a two-line label would push
          // the column past the cell height. Ellipsis is only
          // a safety net — at 13 px every label fits on one
          // line in the real font.
          Text(
            mood.labelRoman,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: AppFonts.jakarta(
              color: screenTheme.textPrimary,
              fontSize: 13,
              fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
              // v4.12 — a subtle dark drop shadow keeps the label
              // crisp over the dark storm valley (and the other
              // dark scenes); light scenes keep plain text.
              shadows: screenTheme.isDarkScene
                  ? const <Shadow>[
                      Shadow(
                        color: Color(0x40000000),
                        blurRadius: 6,
                        offset: Offset(0, 1),
                      ),
                    ]
                  : null,
            ),
          ),
        ],
      ),
    );
  }
}

/// Gradient orb shown only when the mood PNG is missing (a fresh
/// pull before the delivered asset files are placed). Keeps the
/// selector usable instead of a broken image.
class _FallbackOrb extends StatelessWidget {
  const _FallbackOrb({
    required this.mood,
    required this.orbTheme,
    required this.size,
  });

  final Mood mood;
  final MoodTheme orbTheme;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Container(
      // Match the responsive real-orb diameter.
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: RadialGradient(
          center: const Alignment(-0.35, -0.4),
          radius: 0.95,
          colors: [
            Colors.white.withValues(alpha: 0.9),
            orbTheme.orbGlow.withValues(alpha: 0.75),
            orbTheme.orbBase.withValues(alpha: 0.9),
            orbTheme.orbBase,
          ],
          stops: const [0.0, 0.22, 0.6, 1.0],
        ),
        border: Border.all(
          color: Colors.white.withValues(alpha: 0.65),
          width: 1.5,
        ),
      ),
      child: Stack(
        children: [
          Positioned(
            top: size * 0.13,
            left: size * 0.17,
            child: Container(
              width: size * 0.36,
              height: size * 0.19,
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.75),
                borderRadius: BorderRadius.circular(size * 0.1),
              ),
            ),
          ),
          Center(
            // v1.12.1 — dark shadow so the white icon survives
            // pale orbBase colours (Khush orange, Pur-Sukoon rose).
            child: Icon(
              mood.icon,
              color: Colors.white,
              size: size * 0.4,
              shadows: const <Shadow>[
                Shadow(color: Color(0x73000000), blurRadius: 6),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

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
class MoodOrb extends StatefulWidget {
  const MoodOrb({
    super.key,
    required this.mood,
    required this.screenTheme,
    required this.selected,
    required this.onTap,
    this.onTapWithOrigin,
    this.floatDelay = Duration.zero,
  });

  final Mood mood;
  final MoodTheme screenTheme;
  final bool selected;
  final VoidCallback onTap;

  /// Optional tap callback supplying the global screen coordinates of
  /// the tap (or the orb center if triggered programmatically), used to
  /// anchor the Venom liquid takeover wave.
  final ValueChanged<Offset>? onTapWithOrigin;

  /// Stagger for the floating animation (set by the grid position).
  final Duration floatDelay;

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
  State<MoodOrb> createState() => _MoodOrbState();
}

class _MoodOrbState extends State<MoodOrb> {
  Offset? _lastTapGlobalPosition;

  void _handleTap() {
    Offset? origin = _lastTapGlobalPosition;
    _lastTapGlobalPosition = null;
    if (origin == null) {
      final RenderObject? ro = context.findRenderObject();
      if (ro is RenderBox && ro.hasSize) {
        origin = ro.localToGlobal(ro.size.center(Offset.zero));
      }
    }
    if (widget.onTapWithOrigin != null && origin != null) {
      widget.onTapWithOrigin!(origin);
    } else {
      widget.onTap();
    }
  }

  @override
  Widget build(BuildContext context) {
    final MoodTheme orbTheme = MoodTheme.byMood[widget.mood]!;

    return GestureDetector(
      onTapDown: (TapDownDetails details) {
        _lastTapGlobalPosition = details.globalPosition;
      },
      onTapCancel: () {
        _lastTapGlobalPosition = null;
      },
      onTap: _handleTap,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          AnimatedScale(
            scale: widget.selected ? 1.12 : 1.0,
            duration: const Duration(milliseconds: 250),
            curve: Curves.easeOutBack,
            child: Container(
              // v4.5 — 70 px (was 84 px), so both rows of 3 orbs
              // fit above the bottom nav with zero scrolling.
              width: 70,
              height: 70,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                boxShadow: [
                  if (widget.selected)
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
                MoodOrb.assetFor(widget.mood),
                width: 70,
                height: 70,
                fit: BoxFit.contain,
                errorBuilder: (context, error, stackTrace) =>
                    _FallbackOrb(mood: widget.mood, orbTheme: orbTheme),
              ),
            ),
          )
              .animate(onPlay: (controller) => controller.repeat(reverse: true))
              .moveY(
                begin: 0,
                end: -5,
                duration: 2600.ms,
                delay: widget.floatDelay,
                curve: Curves.easeInOut,
              ),
          const SizedBox(height: 6),
          // Single-line label (v4.5): the orb grid cells are
          // 101–111 px wide, and a two-line label would push
          // the column past the cell height. Ellipsis is only
          // a safety net — at 13 px every label fits on one
          // line in the real font.
          Text(
            widget.mood.labelRoman,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: AppFonts.jakarta(
              color: widget.screenTheme.textPrimary,
              fontSize: 13,
              fontWeight: widget.selected ? FontWeight.w700 : FontWeight.w500,
              // v4.12 — a subtle dark drop shadow keeps the label
              // crisp over the dark storm valley (and the other
              // dark scenes); light scenes keep plain text.
              shadows: widget.screenTheme.isDarkScene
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
  const _FallbackOrb({required this.mood, required this.orbTheme});

  final Mood mood;
  final MoodTheme orbTheme;

  @override
  Widget build(BuildContext context) {
    return Container(
      // v4.5 — 70 px to match the real orb.
      width: 70,
      height: 70,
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
            top: 9,
            left: 12,
            child: Container(
              width: 25,
              height: 13,
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.75),
                borderRadius: BorderRadius.circular(7),
              ),
            ),
          ),
          Center(
            child: Icon(mood.icon, color: Colors.white, size: 28),
          ),
        ],
      ),
    );
  }
}

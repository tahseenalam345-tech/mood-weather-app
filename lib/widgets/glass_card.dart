import 'dart:ui';

import 'package:material_ui/material_ui.dart';

/// Liquid-glass card from the v3 reference (the reusable container
/// style for MOOD LOG, WEEKLY REPORT and the Share button).
///
/// `ClipRRect(borderRadius 24)` + `BackdropFilter` blur (sigma 22) +
/// a linear white gradient fill (0.30 top-left → 0.10 bottom-right)
/// + a 1.5px specular border whose gradient runs white 0.75
/// (top-left) → white 0.15 (bottom-right). The gradient border is
/// built as an outer gradient container with a 1.5px inset inner
/// container, because `Border` itself cannot carry a gradient.
///
/// v3.1: pass [accent] (the active mood's accent colour) and the
/// border gradient is tinted by the mood — a soft accent glow along
/// the card's edge, so the card visibly belongs to the current
/// mood. The glass fill stays neutral frosted white for
/// readability. When no accent is passed the border stays the
/// reference white specular.
class GlassCard extends StatelessWidget {
  const GlassCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(18),
    this.borderRadius = 24,
    this.accent,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final double borderRadius;

  /// Mood accent tint for the card's border glow (v3.1).
  final Color? accent;

  @override
  Widget build(BuildContext context) {
    final Color? accent = this.accent;
    return ClipRRect(
      borderRadius: BorderRadius.circular(borderRadius),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 22, sigmaY: 22),
        child: Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(borderRadius),
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: accent == null
                  ? <Color>[
                      Colors.white.withValues(alpha: 0.75),
                      Colors.white.withValues(alpha: 0.15),
                    ]
                  : <Color>[
                      accent.withValues(alpha: 0.55),
                      Colors.white.withValues(alpha: 0.35),
                      accent.withValues(alpha: 0.15),
                    ],
              stops: accent == null
                  ? null
                  : const <double>[0.0, 0.5, 1.0],
            ),
          ),
          child: Container(
            margin: const EdgeInsets.all(1.5),
            padding: padding,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(borderRadius - 1.5),
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  Colors.white.withValues(alpha: 0.30),
                  Colors.white.withValues(alpha: 0.10),
                ],
              ),
            ),
            child: child,
          ),
        ),
      ),
    );
  }
}

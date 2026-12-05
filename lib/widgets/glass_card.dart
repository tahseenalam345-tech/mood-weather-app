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
class GlassCard extends StatelessWidget {
  const GlassCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(18),
    this.borderRadius = 24,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final double borderRadius;

  @override
  Widget build(BuildContext context) {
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
              colors: [
                Colors.white.withValues(alpha: 0.75),
                Colors.white.withValues(alpha: 0.15),
              ],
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

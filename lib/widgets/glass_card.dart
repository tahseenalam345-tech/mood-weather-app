import 'dart:ui';

import 'package:material_ui/material_ui.dart';

/// Frosted-glass card from the liquid design: translucent white fill,
/// soft border, background blur.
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
        filter: ImageFilter.blur(sigmaX: 14, sigmaY: 14),
        child: Container(
          padding: padding,
          decoration: BoxDecoration(
            color: const Color(0x33FFFFFF),
            borderRadius: BorderRadius.circular(borderRadius),
            border: Border.all(
              color: const Color(0x59FFFFFF),
              width: 1,
            ),
          ),
          child: child,
        ),
      ),
    );
  }
}

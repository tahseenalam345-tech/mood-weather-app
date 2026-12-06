import 'dart:ui';

import 'package:material_ui/material_ui.dart';

import '../theme/mood_theme.dart';

/// Liquid-glass card from the v3 reference (the reusable container
/// style for MOOD LOG, WEEKLY REPORT and the Share button).
///
/// `ClipRRect(borderRadius 24)` + `BackdropFilter` blur (sigma 22) +
/// a linear gradient fill + a 1.5px specular border whose gradient
/// runs bright (top-left) → dim (bottom-right). The gradient border
/// is built as an outer gradient container with a 1.5px inset inner
/// container, because `Border` itself cannot carry a gradient.
///
/// v3.1: pass [accent] (the active mood's accent colour) and the
/// border gradient is tinted by the mood — a soft accent glow along
/// the card's edge, so the card visibly belongs to the current
/// mood.
///
/// v4: pass [theme] (the active mood's [MoodTheme]) and the glass
/// itself adapts to the video scene behind it — light scenes keep
/// the white frosted fill (white 0.28), dark scenes switch to a
/// dark-tinted fill (black 0.25) with a brighter white specular
/// border, so the card stays readable over live rain, fire, stars
/// and fog. When no theme is passed the fill stays the v3 white
/// frosted glass (used by the share card and by standalone tests).
class GlassCard extends StatelessWidget {
  const GlassCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(18),
    this.borderRadius = 24,
    this.accent,
    this.theme,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final double borderRadius;

  /// Mood accent tint for the card's border glow (v3.1).
  final Color? accent;

  /// Active mood's theme (v4) — drives the adaptive glass fill
  /// and border for the video scene behind the card.
  final MoodTheme? theme;

  @override
  Widget build(BuildContext context) {
    final Color? accent = this.accent;
    final MoodTheme? theme = this.theme;

    // Fill gradient: theme's card fill fading to 35% of itself
    // (light: white 0.28 → 0.10, as in the v3 reference; dark:
    // black 0.25 → 0.09). Without a theme, the v3 white fill.
    final List<Color> fillColors = theme == null
        ? <Color>[
            Colors.white.withValues(alpha: 0.30),
            Colors.white.withValues(alpha: 0.10),
          ]
        : <Color>[
            theme.cardFill,
            theme.cardFill.withValues(alpha: theme.cardFill.a * 0.35),
          ];

    // Border gradient: theme's card border fading to 35% of itself
    // (light: white 0.75 → 0.26; dark: white 0.90 → 0.31), or the
    // accent-tinted three-stop gradient when an accent is passed.
    final List<Color> borderColors;
    final List<double>? borderStops;
    if (accent == null) {
      borderColors = theme == null
          ? <Color>[
              Colors.white.withValues(alpha: 0.75),
              Colors.white.withValues(alpha: 0.15),
            ]
          : <Color>[
              theme.cardBorder,
              theme.cardBorder
                  .withValues(alpha: theme.cardBorder.a * 0.35),
            ];
      borderStops = null;
    } else {
      final Color borderBase =
          theme?.cardBorder ?? Colors.white.withValues(alpha: 0.35);
      borderColors = <Color>[
        accent.withValues(alpha: 0.55),
        borderBase,
        accent.withValues(alpha: 0.15),
      ];
      borderStops = const <double>[0.0, 0.5, 1.0];
    }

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
              colors: borderColors,
              stops: borderStops,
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
                colors: fillColors,
              ),
            ),
            child: child,
          ),
        ),
      ),
    );
  }
}

import 'dart:ui';

import 'package:material_ui/material_ui.dart';

import '../theme/mood_theme.dart';

/// Liquid-glass card from the v3 reference (the reusable container
/// style for MOOD LOG, WEEKLY REPORT and the Share button).
///
/// `ClipRRect(borderRadius 24)` + `BackdropFilter` blur (sigma 10
/// since v1.9.1 — visually the same frost, far cheaper on GPU) +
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
/// itself adapts to the background behind it — light scenes keep
/// the white frosted fill (white 0.28), dark scenes switch to a
/// dark-tinted fill (black 0.25) with a brighter white specular
/// border, so the card stays readable over live rain, fire, stars
/// and fog. When no theme is passed the fill stays the v3 white
/// frosted glass (used by the share card and by standalone tests).
///
/// v1.9.1 perf: [frosted] false renders the SAME card without a
/// BackdropFilter — a translucent gradient fill (alpha boosted to
/// keep text contrast identical without the blur) + the same
/// specular gradient border. Used for small/repeated items
/// (metric tiles, list entries, stat chips) so only the 2–3 main
/// large cards per screen pay for a live backdrop blur.
class GlassCard extends StatelessWidget {
  const GlassCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(18),
    this.borderRadius = 24,
    this.accent,
    this.theme,
    this.frosted = true,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final double borderRadius;

  /// Mood accent tint for the card's border glow (v3.1).
  final Color? accent;

  /// Active mood's theme (v4) — drives the adaptive glass fill
  /// and border for the background behind the card.
  final MoodTheme? theme;

  /// True (default): real BackdropFilter frosted glass.
  /// False: flat translucent glass, no backdrop blur (v1.9.1).
  final bool frosted;

  @override
  Widget build(BuildContext context) {
    final Color? accent = this.accent;
    final MoodTheme? theme = this.theme;

    // Fill gradient: theme's card fill fading toward the
    // bottom-right. v1.12.1 — the fade stops at 60% of the fill
    // (was 35%): at 35% the bottom-right corner of every frosted
    // card was nearly bare artwork, and small text there fell to
    // ~2–3:1 over bright patches. Without a theme the fill is
    // dark obsidian glass — the no-theme callers (Audio Studio
    // banner, onboarding city card) put WHITE text on this card
    // over dark surfaces, and the old white 0.30 fallback washed
    // that text out to ~2.5:1.
    // Flat (non-frosted) cards boost the fill alpha and fade less,
    // so text contrast over the live scene matches the blurred
    // version without paying for the blur (v1.9.1).
    final Color baseFill =
        theme?.cardFill ?? const Color(0x8C14182E);
    final List<Color> fillColors = frosted
        ? <Color>[
            baseFill,
            baseFill.withValues(alpha: baseFill.a * 0.60),
          ]
        : <Color>[
            baseFill.withValues(
                alpha: (baseFill.a + 0.14).clamp(0.0, 0.92)),
            baseFill.withValues(
                alpha: ((baseFill.a + 0.14) * 0.85).clamp(0.0, 0.92)),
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

    final Widget card = Container(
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
    );
    return ClipRRect(
      borderRadius: BorderRadius.circular(borderRadius),
      // v1.9.1 perf: sigma 10 (was 22) — the frost reads the
      // same, the GPU blur cost drops sharply. Flat cards skip
      // the BackdropFilter entirely.
      child: frosted
          ? BackdropFilter(
              filter: ImageFilter.blur(sigmaX: 10, sigmaY: 10),
              child: card,
            )
          : card,
    );
  }
}

import 'package:material_ui/material_ui.dart';

import '../theme/mood_theme.dart';

/// Liquid-glass card from the v3 reference (the reusable container
/// style for MOOD LOG, WEEKLY REPORT and the Share button).
///
/// `ClipRRect(borderRadius 24)` + a translucent linear-gradient
/// faux-glass fill + a 1.5px specular border whose gradient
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
/// v1.13.0 lightweight rendering: NO BackdropFilter anywhere —
/// every card is Settings-style faux glass (translucent gradient
/// fill, alpha boosted so text contrast matches the old blurred
/// version, + the same specular gradient border). Real-time
/// backdrop blur over animated backgrounds was the main scroll
/// jank source on Home/Weather/Log/Report; [frosted] is kept
/// only so existing call sites compile unchanged.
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

  /// Legacy flag (v1.13.0): ignored — all cards render the same
  /// faux-glass fill with no backdrop blur.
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
    // v1.13.0 faux glass: the fill alpha is boosted (+0.14, the
    // old flat-card values) and fades only to 85% of itself, so
    // text contrast over the artwork matches the blurred
    // version with zero GPU blur cost. (The literal Settings
    // alphas — white 0.16→0.06 / black 0.42→0.28 — would undo
    // the v1.12.1 contrast audit over bright artwork, so the
    // theme fill stays the floor.)
    final Color baseFill = theme?.cardFill ?? const Color(0x8C14182E);
    final List<Color> fillColors = <Color>[
      baseFill.withValues(alpha: (baseFill.a + 0.14).clamp(0.0, 0.92)),
      baseFill.withValues(alpha: ((baseFill.a + 0.14) * 0.85).clamp(0.0, 0.92)),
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
              theme.cardBorder.withValues(alpha: theme.cardBorder.a * 0.35),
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
      child: card,
    );
  }
}

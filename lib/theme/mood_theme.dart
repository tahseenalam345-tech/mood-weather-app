import 'package:material_ui/material_ui.dart';

import '../models/mood.dart';

/// Visual theme for one mood, sampled from the final liquid mockups:
/// flowing gradients, glossy translucent blobs, glass cards, white text.
///
/// v3: the app background is now the light mesh gradient from the
/// reference image (peach/cream/rose/lavender), so UI text is dark
/// charcoal ink, not white. The per-mood gradient/blob/orb colours
/// below are still used by the weather particles and the share card.
class MoodTheme {
  /// Ink colours for text on the light liquid-glass (mesh)
  /// background — dark charcoal, as in the reference image.
  static const Color ink = Color(0xFF2D2638);
  static const Color inkSoft = Color(0xB32D2638);
  static const Color inkFaint = Color(0x8C2D2638);

  const MoodTheme({
    required this.gradientTop,
    required this.gradientMiddle,
    required this.gradientBottom,
    required this.blobOne,
    required this.blobTwo,
    required this.orbBase,
    required this.orbGlow,
    required this.accent,
    required this.cardFill,
    required this.cardBorder,
    required this.textPrimary,
    required this.textSecondary,
  });

  /// Background gradient, top to bottom.
  final Color gradientTop;
  final Color gradientMiddle;
  final Color gradientBottom;

  /// Colours of the two big translucent liquid blobs.
  final Color blobOne;
  final Color blobTwo;

  /// Glossy orb colours for this mood.
  final Color orbBase;
  final Color orbGlow;

  /// Accent used for buttons and highlights.
  final Color accent;

  /// Frosted-glass card fill and border.
  final Color cardFill;
  final Color cardBorder;

  /// Text colours on the gradient background.
  final Color textPrimary;
  final Color textSecondary;

  /// Interpolates between two themes. Used by the Phase 2 weather
  /// painters; Phase 1 morphs through AnimatedContainer instead.
  static MoodTheme lerp(MoodTheme a, MoodTheme b, double t) {
    return MoodTheme(
      gradientTop: Color.lerp(a.gradientTop, b.gradientTop, t)!,
      gradientMiddle: Color.lerp(a.gradientMiddle, b.gradientMiddle, t)!,
      gradientBottom: Color.lerp(a.gradientBottom, b.gradientBottom, t)!,
      blobOne: Color.lerp(a.blobOne, b.blobOne, t)!,
      blobTwo: Color.lerp(a.blobTwo, b.blobTwo, t)!,
      orbBase: Color.lerp(a.orbBase, b.orbBase, t)!,
      orbGlow: Color.lerp(a.orbGlow, b.orbGlow, t)!,
      accent: Color.lerp(a.accent, b.accent, t)!,
      cardFill: Color.lerp(a.cardFill, b.cardFill, t)!,
      cardBorder: Color.lerp(a.cardBorder, b.cardBorder, t)!,
      textPrimary: Color.lerp(a.textPrimary, b.textPrimary, t)!,
      textSecondary: Color.lerp(a.textSecondary, b.textSecondary, t)!,
    );
  }

  static const Map<Mood, MoodTheme> byMood = {
    // Khush — warm orange / pink / violet liquid, sunny.
    Mood.khush: MoodTheme(
      gradientTop: Color(0xFFFFB07A),
      gradientMiddle: Color(0xFFF78FB8),
      gradientBottom: Color(0xFF7B61FF),
      blobOne: Color(0xFFFF9E64),
      blobTwo: Color(0xFFB388FF),
      orbBase: Color(0xFFFF8A3D),
      orbGlow: Color(0xFFFFC46B),
      accent: Color(0xFFFF8A3D),
      cardFill: Color(0x33FFFFFF),
      cardBorder: Color(0x59FFFFFF),
      textPrimary: MoodTheme.ink,
      textSecondary: MoodTheme.inkSoft,
    ),
    // Udaas — cool blue / violet liquid, rain and soft lightning.
    Mood.udaas: MoodTheme(
      gradientTop: Color(0xFF7C8CF8),
      gradientMiddle: Color(0xFF5B5BD6),
      gradientBottom: Color(0xFF2E2A6B),
      blobOne: Color(0xFF8FA8FF),
      blobTwo: Color(0xFF5E5CE6),
      orbBase: Color(0xFF6C6CF0),
      orbGlow: Color(0xFF9DB4FF),
      accent: Color(0xFF9DB4FF),
      cardFill: Color(0x33FFFFFF),
      cardBorder: Color(0x59FFFFFF),
      textPrimary: MoodTheme.ink,
      textSecondary: MoodTheme.inkSoft,
    ),
    // Ghussa — deep red / charcoal liquid storm.
    Mood.ghussa: MoodTheme(
      gradientTop: Color(0xFF8E2B3B),
      gradientMiddle: Color(0xFF3A0F1E),
      gradientBottom: Color(0xFF16060D),
      blobOne: Color(0xFFC94B5E),
      blobTwo: Color(0xFF5C1A24),
      orbBase: Color(0xFFE5484D),
      orbGlow: Color(0xFFFF6B5E),
      accent: Color(0xFFFF6B5E),
      cardFill: Color(0x33FFFFFF),
      cardBorder: Color(0x59FFFFFF),
      textPrimary: MoodTheme.ink,
      textSecondary: MoodTheme.inkSoft,
    ),
    // Thaka Hua — deep indigo night, moon and shooting stars.
    Mood.thakaHua: MoodTheme(
      gradientTop: Color(0xFF1B2A6B),
      gradientMiddle: Color(0xFF101A45),
      gradientBottom: Color(0xFF05081F),
      blobOne: Color(0xFF3D5AFE),
      blobTwo: Color(0xFF1E2A5E),
      orbBase: Color(0xFF4F7CFF),
      orbGlow: Color(0xFF8FB8FF),
      accent: Color(0xFF8FB8FF),
      cardFill: Color(0x33FFFFFF),
      cardBorder: Color(0x59FFFFFF),
      textPrimary: MoodTheme.ink,
      textSecondary: MoodTheme.inkSoft,
    ),
    // Pareshan — grey / lavender liquid fog (derived from the same
    // liquid language; no mockup image was generated for this mood).
    Mood.pareshan: MoodTheme(
      gradientTop: Color(0xFF9A93B8),
      gradientMiddle: Color(0xFF6E6A8C),
      gradientBottom: Color(0xFF3E3B55),
      blobOne: Color(0xFFC9C3E0),
      blobTwo: Color(0xFF57547A),
      orbBase: Color(0xFFB9B3D6),
      orbGlow: Color(0xFFDCD7F2),
      accent: Color(0xFFDCD7F2),
      cardFill: Color(0x33FFFFFF),
      cardBorder: Color(0x59FFFFFF),
      textPrimary: MoodTheme.ink,
      textSecondary: MoodTheme.inkSoft,
    ),
    // Pur-Sukoon — mint / teal liquid calm, floating leaves.
    Mood.purSukoon: MoodTheme(
      gradientTop: Color(0xFF7FD6B5),
      gradientMiddle: Color(0xFF3FA98C),
      gradientBottom: Color(0xFF14524A),
      blobOne: Color(0xFF9BE8C8),
      blobTwo: Color(0xFF2E8C7A),
      orbBase: Color(0xFF2FBF9B),
      orbGlow: Color(0xFF8CEBCB),
      accent: Color(0xFF8CEBCB),
      cardFill: Color(0x33FFFFFF),
      cardBorder: Color(0x59FFFFFF),
      textPrimary: MoodTheme.ink,
      textSecondary: MoodTheme.inkSoft,
    ),
  };
}

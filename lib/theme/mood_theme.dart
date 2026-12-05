import 'package:material_ui/material_ui.dart';

import '../models/mood.dart';

/// Visual theme for one mood (v3.1 — dynamic mood theming).
///
/// Each mood maps to a cohesive visual state: a 4-point mesh
/// gradient (the exact colours from the user's spec), a soft
/// ambient Lottie animation, glossy orb colours, and a readable
/// accent. Changing the mood animates the ENTIRE screen over
/// 600 ms — the mesh colours cross-fade, the hero swaps to the
/// mood's 3D liquid variation, the ambient Lottie cross-fades,
/// and the cards/nav adopt the accent.
///
/// All six meshes are light pastels, so UI text stays dark
/// charcoal ink on every mood — contrast is readable everywhere.
/// The accent is a deeper cut of the mood's palette so it stays
/// legible on light glass (bottom nav, today borders, bars).
class MoodTheme {
  /// Ink colours for text on the light liquid-glass (mesh)
  /// background — dark charcoal, as in the reference image.
  static const Color ink = Color(0xFF2D2638);
  static const Color inkSoft = Color(0xB32D2638);
  static const Color inkFaint = Color(0x8C2D2638);

  const MoodTheme({
    required this.meshColors,
    required this.gradientTop,
    required this.gradientMiddle,
    required this.gradientBottom,
    required this.blobOne,
    required this.blobTwo,
    required this.orbBase,
    required this.orbGlow,
    required this.accent,
    required this.ambientLottie,
    required this.cardFill,
    required this.cardBorder,
    required this.textPrimary,
    required this.textSecondary,
  });

  /// The 4 mesh-gradient points for this mood, in the order the
  /// mesh package blends them. These are the exact spec colours.
  final List<Color> meshColors;

  /// Background gradient, top to bottom — the first three mesh
  /// points, kept for the share card and the particle canvas.
  final Color gradientTop;
  final Color gradientMiddle;
  final Color gradientBottom;

  /// Colours of the soft ambient glows / fog tints.
  final Color blobOne;
  final Color blobTwo;

  /// Glossy orb colours for this mood.
  final Color orbBase;
  final Color orbGlow;

  /// Accent used for the bottom nav selection, today borders,
  /// progress bars and highlights. A deeper cut of the palette,
  /// so it stays readable on light glass.
  final Color accent;

  /// Ambient Lottie animation for this mood (Meteocons, MIT).
  /// A real animation — never a drawn shape.
  final String ambientLottie;

  /// Frosted-glass card fill and border.
  final Color cardFill;
  final Color cardBorder;

  /// Text colours on the gradient background.
  final Color textPrimary;
  final Color textSecondary;

  /// Interpolates between two themes. Used by the 600 ms screen
  /// morph (mesh colours, glows, accents) and by the weather
  /// particle canvas.
  static MoodTheme lerp(MoodTheme a, MoodTheme b, double t) {
    List<Color> lerpMesh() {
      final int n = a.meshColors.length;
      return List<Color>.generate(
        n,
        (i) => Color.lerp(a.meshColors[i], b.meshColors[i], t)!,
      );
    }

    return MoodTheme(
      meshColors: lerpMesh(),
      gradientTop: Color.lerp(a.gradientTop, b.gradientTop, t)!,
      gradientMiddle: Color.lerp(a.gradientMiddle, b.gradientMiddle, t)!,
      gradientBottom: Color.lerp(a.gradientBottom, b.gradientBottom, t)!,
      blobOne: Color.lerp(a.blobOne, b.blobOne, t)!,
      blobTwo: Color.lerp(a.blobTwo, b.blobTwo, t)!,
      orbBase: Color.lerp(a.orbBase, b.orbBase, t)!,
      orbGlow: Color.lerp(a.orbGlow, b.orbGlow, t)!,
      accent: Color.lerp(a.accent, b.accent, t)!,
      ambientLottie: t < 0.5 ? a.ambientLottie : b.ambientLottie,
      cardFill: Color.lerp(a.cardFill, b.cardFill, t)!,
      cardBorder: Color.lerp(a.cardBorder, b.cardBorder, t)!,
      textPrimary: Color.lerp(a.textPrimary, b.textPrimary, t)!,
      textSecondary: Color.lerp(a.textSecondary, b.textSecondary, t)!,
    );
  }

  static const Map<Mood, MoodTheme> byMood = {
    // Khush — warm golden peach & soft amber, warm sunlight glow.
    Mood.khush: MoodTheme(
      meshColors: <Color>[
        Color(0xFFFDE4D2),
        Color(0xFFF7C5A8),
        Color(0xFFE8B4B8),
        Color(0xFFF2B880),
      ],
      gradientTop: Color(0xFFFDE4D2),
      gradientMiddle: Color(0xFFF7C5A8),
      gradientBottom: Color(0xFFE8B4B8),
      blobOne: Color(0xFFFFC98A),
      blobTwo: Color(0xFFF2A0B5),
      orbBase: Color(0xFFF28C3C),
      orbGlow: Color(0xFFFFC46B),
      accent: Color(0xFFC96A1B),
      ambientLottie: 'assets/lottie/clear-day.json',
      cardFill: Color(0x33FFFFFF),
      cardBorder: Color(0x59FFFFFF),
      textPrimary: MoodTheme.ink,
      textSecondary: MoodTheme.inkSoft,
    ),
    // Udaas — misty cool blue, slate & soft lavender, soft cool mist.
    Mood.udaas: MoodTheme(
      meshColors: <Color>[
        Color(0xFFDCE6F2),
        Color(0xFFB5C7E3),
        Color(0xFF9EA8C9),
        Color(0xFFC7D3EA),
      ],
      gradientTop: Color(0xFFDCE6F2),
      gradientMiddle: Color(0xFFB5C7E3),
      gradientBottom: Color(0xFF9EA8C9),
      blobOne: Color(0xFFA8BFE3),
      blobTwo: Color(0xFF8B9CC9),
      orbBase: Color(0xFF6C7FD6),
      orbGlow: Color(0xFF9DB4FF),
      accent: Color(0xFF5B7BC0),
      ambientLottie: 'assets/lottie/rain.json',
      cardFill: Color(0x33FFFFFF),
      cardBorder: Color(0x59FFFFFF),
      textPrimary: MoodTheme.ink,
      textSecondary: MoodTheme.inkSoft,
    ),
    // Ghussa — warm coral, terracotta & deep sunset rose, ember glow.
    Mood.ghussa: MoodTheme(
      meshColors: <Color>[
        Color(0xFFFAD2CC),
        Color(0xFFF29B8E),
        Color(0xFFC97B84),
        Color(0xFFE8A49B),
      ],
      gradientTop: Color(0xFFFAD2CC),
      gradientMiddle: Color(0xFFF29B8E),
      gradientBottom: Color(0xFFC97B84),
      blobOne: Color(0xFFF2A08E),
      blobTwo: Color(0xFFC97B84),
      orbBase: Color(0xFFE5484D),
      orbGlow: Color(0xFFFF6B5E),
      accent: Color(0xFFB03A2E),
      ambientLottie: 'assets/lottie/thunderstorms.json',
      cardFill: Color(0x33FFFFFF),
      cardBorder: Color(0x59FFFFFF),
      textPrimary: MoodTheme.ink,
      textSecondary: MoodTheme.inkSoft,
    ),
    // Thaka Hua — deep twilight indigo, dusty plum & muted
    // periwinkle, calm night ambiance.
    Mood.thakaHua: MoodTheme(
      meshColors: <Color>[
        Color(0xFFD5D0E5),
        Color(0xFFA39BC2),
        Color(0xFF7A7299),
        Color(0xFFB7B0D4),
      ],
      gradientTop: Color(0xFFD5D0E5),
      gradientMiddle: Color(0xFFA39BC2),
      gradientBottom: Color(0xFF7A7299),
      blobOne: Color(0xFF9B8FC0),
      blobTwo: Color(0xFF6E6590),
      orbBase: Color(0xFF6E6390),
      orbGlow: Color(0xFFA99BD6),
      accent: Color(0xFF5E5480),
      ambientLottie: 'assets/lottie/clear-night.json',
      cardFill: Color(0x33FFFFFF),
      cardBorder: Color(0x59FFFFFF),
      textPrimary: MoodTheme.ink,
      textSecondary: MoodTheme.inkSoft,
    ),
    // Pareshan — soft violet, swirling orchid & cool lilac.
    Mood.pareshan: MoodTheme(
      meshColors: <Color>[
        Color(0xFFE5D9F2),
        Color(0xFFC3B1E1),
        Color(0xFF9A86BD),
        Color(0xFFD5C6EC),
      ],
      gradientTop: Color(0xFFE5D9F2),
      gradientMiddle: Color(0xFFC3B1E1),
      gradientBottom: Color(0xFF9A86BD),
      blobOne: Color(0xFFBFA8E0),
      blobTwo: Color(0xFF8F7BB8),
      orbBase: Color(0xFF8B6FC0),
      orbGlow: Color(0xFFC9B3EA),
      accent: Color(0xFF6F4FA3),
      ambientLottie: 'assets/lottie/fog.json',
      cardFill: Color(0x33FFFFFF),
      cardBorder: Color(0x59FFFFFF),
      textPrimary: MoodTheme.ink,
      textSecondary: MoodTheme.inkSoft,
    ),
    // Pur-Sukoon — soft pastel rose, sage-blush & pearlescent pink.
    Mood.purSukoon: MoodTheme(
      meshColors: <Color>[
        Color(0xFFF8E1E7),
        Color(0xFFE6BCCD),
        Color(0xFFC49BB0),
        Color(0xFFEFD2DC),
      ],
      gradientTop: Color(0xFFF8E1E7),
      gradientMiddle: Color(0xFFE6BCCD),
      gradientBottom: Color(0xFFC49BB0),
      blobOne: Color(0xFFE3A8BC),
      blobTwo: Color(0xFFC49BB0),
      orbBase: Color(0xFFC97B96),
      orbGlow: Color(0xFFE8B4C4),
      accent: Color(0xFFA85A70),
      ambientLottie: 'assets/lottie/pollen-flower.json',
      cardFill: Color(0x33FFFFFF),
      cardBorder: Color(0x59FFFFFF),
      textPrimary: MoodTheme.ink,
      textSecondary: MoodTheme.inkSoft,
    ),
  };
}

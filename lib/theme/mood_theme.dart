import 'package:material_ui/material_ui.dart';

import '../models/mood.dart';

/// Visual theme for one mood (v4 — live video atmosphere).
///
/// Each mood maps to a cohesive visual state: a 4-point mesh
/// gradient (the exact colours from the user's spec, kept as the
/// fallback when the mood's video file is missing), a soft ambient
/// Lottie animation, glossy orb colours, and a readable accent.
/// Changing the mood animates the whole screen over 600 ms — the
/// mesh colours cross-fade, the hero swaps to the mood's 3D liquid
/// variation, the video cross-fades, and the cards/nav adopt the
/// accent.
///
/// v4 — adaptive contrast: the video scenes are NOT all light.
/// Light/warm scenes (Khush, Pur-Sukoon) keep dark charcoal ink
/// on light frosted glass (white 0.28). Dark/moody scenes (Udaas,
/// Ghussa, Thaka Hua, Pareshan) switch to crisp white text
/// (#FFFFFF / #F5F3F7) on dark-tinted frosted glass (black 0.25 +
/// 1.2px white specular border), so every label, quote and
/// progress bar stays 100% readable over the live rain, fire,
/// stars and fog. The accent is a brighter cut of the palette on
/// dark scenes, so the bottom nav, today rings and bars stay
/// visible on dark video.
class MoodTheme {
  /// Ink colours for text on the light liquid-glass (mesh)
  /// background — dark charcoal, as in the reference image.
  /// These are the light-scene values; dark scenes use white
  /// ([MoodTheme.byMood] entries set [textPrimary] to white).
  static const Color ink = Color(0xFF2D2638);
  static const Color inkSoft = Color(0xB32D2638);
  static const Color inkFaint = Color(0x8C2D2638);

  /// White text for the dark video scenes.
  static const Color paper = Color(0xFFFFFFFF);
  static const Color paperSoft = Color(0xFFF5F3F7);
  static const Color paperFaint = Color(0xB3FFFFFF);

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
    required this.textFaint,
    required this.isDarkScene,
  });

  /// The 4 mesh-gradient points for this mood, in the order the
  /// mesh package blends them. These are the exact spec colours.
  /// In v4 they are the fallback background when the mood's video
  /// file is missing (a fresh pull before the delivered MP4s are
  /// placed); with the video present they sit underneath it,
  /// invisible.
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
  /// progress bars and highlights. A deeper cut of the palette
  /// on light scenes, a brighter cut on dark scenes, so it stays
  /// visible on the video behind the glass.
  final Color accent;

  /// Ambient Lottie animation for this mood (Meteocons, MIT).
  /// A real animation — never a drawn shape. In v4 it is only
  /// layered over the video where it complements it (Thaka Hua
  /// moon, Pareshan fog, Pur-Sukoon pollen); the other moods'
  /// videos already carry their weather.
  final String ambientLottie;

  /// Frosted-glass card fill and border. Light scenes: white
  /// 0.28 fill, white 0.75 border. Dark scenes: black 0.25 fill,
  /// white 0.90 specular border.
  final Color cardFill;
  final Color cardBorder;

  /// Text colours on the mood's background. Light scenes use the
  /// dark charcoal ink; dark scenes use crisp white.
  final Color textPrimary;
  final Color textSecondary;

  /// Faintest text (hints, counts) on the mood's background.
  final Color textFaint;

  /// True when this mood's video scene is dark (Udaas, Ghussa,
  /// Thaka Hua, Pareshan) — white text + dark glass apply.
  /// False for the light/warm scenes (Khush, Pur-Sukoon).
  final bool isDarkScene;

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
      textFaint: Color.lerp(a.textFaint, b.textFaint, t)!,
      isDarkScene: t < 0.5 ? a.isDarkScene : b.isDarkScene,
    );
  }

  static const Map<Mood, MoodTheme> byMood = {
    // Khush — warm golden peach & soft amber, warm sunlight glow.
    // Light scene: dark charcoal text on light frosted glass.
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
      cardFill: Color(0x47FFFFFF),
      cardBorder: Color(0xBFFFFFFF),
      textPrimary: MoodTheme.ink,
      textSecondary: MoodTheme.inkSoft,
      textFaint: MoodTheme.inkFaint,
      isDarkScene: false,
    ),
    // Udaas — misty cool blue, slate & soft lavender, soft cool mist.
    // Dark scene: white text on dark-tinted glass; the rain video
    // is dark, so the accent is a brighter blue.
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
      accent: Color(0xFF8FB0E8),
      ambientLottie: 'assets/lottie/rain.json',
      cardFill: Color(0x40000000),
      cardBorder: Color(0xE6FFFFFF),
      textPrimary: MoodTheme.paper,
      textSecondary: MoodTheme.paperSoft,
      textFaint: MoodTheme.paperFaint,
      isDarkScene: true,
    ),
    // Ghussa — warm coral, terracotta & deep sunset rose, ember glow.
    // Dark scene: white text on dark-tinted glass; the fire video
    // is dark, so the accent is a bright coral.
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
      accent: Color(0xFFFF7A6B),
      ambientLottie: 'assets/lottie/thunderstorms.json',
      cardFill: Color(0x40000000),
      cardBorder: Color(0xE6FFFFFF),
      textPrimary: MoodTheme.paper,
      textSecondary: MoodTheme.paperSoft,
      textFaint: MoodTheme.paperFaint,
      isDarkScene: true,
    ),
    // Thaka Hua — deep twilight indigo, dusty plum & muted
    // periwinkle, calm night ambiance.
    // Dark scene: white text on dark-tinted glass; the starry-sky
    // video is dark, so the accent is a bright lavender.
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
      accent: Color(0xFFB3A5E0),
      ambientLottie: 'assets/lottie/clear-night.json',
      cardFill: Color(0x40000000),
      cardBorder: Color(0xE6FFFFFF),
      textPrimary: MoodTheme.paper,
      textSecondary: MoodTheme.paperSoft,
      textFaint: MoodTheme.paperFaint,
      isDarkScene: true,
    ),
    // Pareshan — soft violet, swirling orchid & cool lilac.
    // Dark scene: white text on dark-tinted glass; the fog video
    // is moody, so the accent is a bright violet.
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
      accent: Color(0xFFB08FE0),
      ambientLottie: 'assets/lottie/fog.json',
      cardFill: Color(0x40000000),
      cardBorder: Color(0xE6FFFFFF),
      textPrimary: MoodTheme.paper,
      textSecondary: MoodTheme.paperSoft,
      textFaint: MoodTheme.paperFaint,
      isDarkScene: true,
    ),
    // Pur-Sukoon — soft pastel rose, sage-blush & pearlescent pink.
    // Light scene: dark charcoal text on light frosted glass.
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
      cardFill: Color(0x47FFFFFF),
      cardBorder: Color(0xBFFFFFFF),
      textPrimary: MoodTheme.ink,
      textSecondary: MoodTheme.inkSoft,
      textFaint: MoodTheme.inkFaint,
      isDarkScene: false,
    ),
  };
}

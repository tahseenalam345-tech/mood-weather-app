import 'package:material_ui/material_ui.dart';

import '../models/mood.dart';

/// Visual theme for one mood (v4.3 — clean, dreamy illustrated
/// atmosphere with realistic 3D overlay PNGs, blended edges).
///
/// Each mood maps to a cohesive visual state: a 4-point pastel
/// mesh gradient (the exact colours from the user's v4.1 spec), a
/// realistic 3D transparent overlay PNG (storm clouds, flames,
/// moon, fog, sakura branch) plus animated sprites (embers, stars,
/// petals) or a painted effect (rain), glossy orb colours, and a
/// readable accent. Changing the mood animates the whole screen
/// over 600 ms — the mesh colours cross-fade, the hero swaps to
/// the mood's 3D liquid variation, the overlay cross-fades, and
/// the cards/nav adopt the accent.
///
/// v4.2 — the flat 2D cartoon Lottie vectors are GONE. The sky is
/// real 3D photorealistic transparent PNG overlays (chroma-keyed
/// from generated art, like the hero orbs) animated full-screen
/// edge-to-edge with flutter_animate / AnimatedBuilder — never a
/// drawn shape, never a flat icon, never a video.
///
/// v4.3 — blending fixes: the Khush sun is no longer a PNG at all
/// (a pure radial golden glow + rotating sunbeam rays, so there
/// are zero hard edges), the Udaas rain is a CustomPainter field
/// (the old rain sprite was too faint to see), the Udaas header
/// text is crisp white over the dark storm clouds, and the bottom
/// nav is solid frosted glass (blur + 0.60 fill) so the Ghussa
/// flames read as a glow behind it, never a wash over the icons.
///
/// v4.1 — adaptive contrast: five moods are bright pastels, so
/// they keep dark charcoal ink on light frosted glass (white
/// 0.28). Only Thaka Hua is a deep twilight indigo scene, so it
/// alone switches to crisp white text (#FFFFFF / #F5F3F7) on
/// dark-tinted frosted glass (black 0.25 + 1.2px white specular
/// border). The accent is a brighter cut of the palette on the
/// dark scene, so the bottom nav, today rings and bars stay
/// visible.
class MoodTheme {
  /// Ink colours for text on the light pastel backgrounds — dark
  /// charcoal, as in the reference image. These are the light
  /// scene values; the dark scene (Thaka Hua) uses white.
  static const Color ink = Color(0xFF2D2638);
  static const Color inkSoft = Color(0xB32D2638);
  static const Color inkFaint = Color(0x8C2D2638);

  /// White text for the dark Thaka Hua scene.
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
    this.ambientOverlay,
    this.ambientSprite,
    required this.cardFill,
    required this.cardBorder,
    required this.textPrimary,
    required this.textSecondary,
    required this.textFaint,
    required this.headerTextColor,
    required this.navFill,
    required this.isDarkScene,
  });

  /// The 4 mesh-gradient points for this mood, in the order the
  /// mesh package blends them. These are the exact v4.1 spec
  /// colours (three stops plus a harmonising fourth point).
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
  /// on light scenes, a brighter cut on the dark scene, so it
  /// stays visible on the background behind the glass.
  final Color accent;

  /// Ambient overlay for this mood (v4.2 — a realistic 3D
  /// transparent PNG, chroma-keyed like the hero orbs, never a
  /// flat 2D vector): the storm-cloud bank, the flame band, the
  /// crescent moon, the fog bank, or the sakura branch. Null for
  /// Khush (v4.3 — the sun is a pure radial glow + rotating
  /// sunbeam rays, no PNG at all, so there are zero hard edges).
  final String? ambientOverlay;

  /// Animated sprite for this mood (v4.2 — a small transparent
  /// PNG driven across the full screen by AnimatedBuilder):
  /// rising embers (Ghussa), twinkling stars (Thaka Hua),
  /// drifting petals (Pur-Sukoon). Null for Khush (the sun glow
  /// and golden bokeh are pure gradients), Udaas (v4.3 — the rain
  /// is a CustomPainter field, the old sprite was too faint to
  /// see), and Pareshan (the fog itself drifts).
  final String? ambientSprite;

  /// Frosted-glass card fill and border. Light scenes: white
  /// 0.28 fill, white 0.75 border. Dark scene: black 0.25 fill,
  /// white 0.90 specular border.
  final Color cardFill;
  final Color cardBorder;

  /// Text colours on the mood's background. Light scenes use the
  /// dark charcoal ink; the dark scene uses crisp white.
  final Color textPrimary;
  final Color textSecondary;

  /// Faintest text (hints, counts) on the mood's background.
  final Color textFaint;

  /// Colour of the top header text — the "Mood Weather" app-bar
  /// title, the greeting, and the app-bar icons. Matches
  /// [textPrimary] except on Udaas (v4.3): the storm clouds cover
  /// the top of the screen, so the header switches to crisp white
  /// (#FFFFFF) while the rest of the screen keeps dark ink on the
  /// light misty blue below the clouds.
  final Color headerTextColor;

  /// Fill of the solid frosted-glass bottom navigation bar
  /// (v4.3). Paired with a BackdropFilter blur, this is opaque
  /// enough that the Ghussa flames and embers read as a warm glow
  /// *behind* the bar, never a wash over the icons and labels:
  /// white 0.60 on light scenes, black 0.60 on the dark scene.
  final Color navFill;

  /// True only for Thaka Hua's deep twilight scene — white text
  /// + dark glass apply. False for the five bright pastel scenes.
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
      ambientOverlay: t < 0.5 ? a.ambientOverlay : b.ambientOverlay,
      ambientSprite: t < 0.5 ? a.ambientSprite : b.ambientSprite,
      cardFill: Color.lerp(a.cardFill, b.cardFill, t)!,
      cardBorder: Color.lerp(a.cardBorder, b.cardBorder, t)!,
      textPrimary: Color.lerp(a.textPrimary, b.textPrimary, t)!,
      textSecondary: Color.lerp(a.textSecondary, b.textSecondary, t)!,
      textFaint: Color.lerp(a.textFaint, b.textFaint, t)!,
      headerTextColor:
          Color.lerp(a.headerTextColor, b.headerTextColor, t)!,
      navFill: Color.lerp(a.navFill, b.navFill, t)!,
      isDarkScene: t < 0.5 ? a.isDarkScene : b.isDarkScene,
    );
  }

  static const Map<Mood, MoodTheme> byMood = {
    // Khush — warm golden peach, soft apricot, creamy sunlight.
    // Light scene: dark charcoal text on light frosted glass.
    Mood.khush: MoodTheme(
      meshColors: <Color>[
        Color(0xFFFDE4D2),
        Color(0xFFF7C5A8),
        Color(0xFFF3B59B),
        Color(0xFFF9D9B8),
      ],
      gradientTop: Color(0xFFFDE4D2),
      gradientMiddle: Color(0xFFF7C5A8),
      gradientBottom: Color(0xFFF3B59B),
      blobOne: Color(0xFFFFC98A),
      blobTwo: Color(0xFFF2A0B5),
      orbBase: Color(0xFFF28C3C),
      orbGlow: Color(0xFFFFC46B),
      accent: Color(0xFFC96A1B),
      // v4.3 — no sun PNG: the sun is a pure radial golden glow
      // + rotating sunbeam rays, so there are zero hard edges.
      ambientOverlay: null,
      cardFill: Color(0x47FFFFFF),
      cardBorder: Color(0xBFFFFFFF),
      textPrimary: MoodTheme.ink,
      textSecondary: MoodTheme.inkSoft,
      textFaint: MoodTheme.inkFaint,
      headerTextColor: MoodTheme.ink,
      navFill: Color(0x99FFFFFF),
      isDarkScene: false,
    ),
    // Udaas — soft misty sky-blue, periwinkle, pastel lavender.
    // Light scene: dark charcoal text on light frosted glass.
    Mood.udaas: MoodTheme(
      meshColors: <Color>[
        Color(0xFFDCE6F2),
        Color(0xFFB8CCE6),
        Color(0xFF9BAED4),
        Color(0xFFC3D2EA),
      ],
      gradientTop: Color(0xFFDCE6F2),
      gradientMiddle: Color(0xFFB8CCE6),
      gradientBottom: Color(0xFF9BAED4),
      blobOne: Color(0xFFA8BFE3),
      blobTwo: Color(0xFF8B9CC9),
      orbBase: Color(0xFF6C7FD6),
      orbGlow: Color(0xFF9DB4FF),
      accent: Color(0xFF5B7BB8),
      ambientOverlay: 'assets/overlays/storm_clouds.png',
      // v4.3 — no rain sprite: the rain is a CustomPainter
      // field (the old sprite was too faint to see).
      ambientSprite: null,
      cardFill: Color(0x47FFFFFF),
      cardBorder: Color(0xBFFFFFFF),
      textPrimary: MoodTheme.ink,
      textSecondary: MoodTheme.inkSoft,
      textFaint: MoodTheme.inkFaint,
      // v4.3 — the storm clouds cover the top of the screen, so
      // the header text is crisp white; the rest of the screen
      // keeps dark ink on the light misty blue.
      headerTextColor: MoodTheme.paper,
      navFill: Color(0x99FFFFFF),
      isDarkScene: false,
    ),
    // Ghussa — soft coral-red, warm terracotta, sunset rose.
    // Light scene: dark charcoal text on light frosted glass.
    Mood.ghussa: MoodTheme(
      meshColors: <Color>[
        Color(0xFFFAD2CC),
        Color(0xFFF29B8E),
        Color(0xFFD97982),
        Color(0xFFE8A49B),
      ],
      gradientTop: Color(0xFFFAD2CC),
      gradientMiddle: Color(0xFFF29B8E),
      gradientBottom: Color(0xFFD97982),
      blobOne: Color(0xFFF2A08E),
      blobTwo: Color(0xFFC97B84),
      orbBase: Color(0xFFE5484D),
      orbGlow: Color(0xFFFF6B5E),
      accent: Color(0xFFC95A4E),
      ambientOverlay: 'assets/overlays/flames.png',
      // Rising glowing embers + warm smoke wisps along the
      // bottom and side edges — the storm, not just the fire.
      ambientSprite: 'assets/overlays/sprite_ember.png',
      cardFill: Color(0x47FFFFFF),
      cardBorder: Color(0xBFFFFFFF),
      textPrimary: MoodTheme.ink,
      textSecondary: MoodTheme.inkSoft,
      textFaint: MoodTheme.inkFaint,
      headerTextColor: MoodTheme.ink,
      navFill: Color(0x99FFFFFF),
      isDarkScene: false,
    ),
    // Thaka Hua — deep twilight indigo, dusty violet, calm night
    // blue. THE dark scene: white text on dark-tinted glass, so
    // the moon and stars read against the night.
    Mood.thakaHua: MoodTheme(
      meshColors: <Color>[
        Color(0xFF2E294E),
        Color(0xFF4A4273),
        Color(0xFF6C6399),
        Color(0xFF3A3460),
      ],
      gradientTop: Color(0xFF2E294E),
      gradientMiddle: Color(0xFF4A4273),
      gradientBottom: Color(0xFF6C6399),
      blobOne: Color(0xFF6E6590),
      blobTwo: Color(0xFF4A4273),
      orbBase: Color(0xFF6E6390),
      orbGlow: Color(0xFFA99BD6),
      accent: Color(0xFFB3A5E0),
      ambientOverlay: 'assets/overlays/moon_3d.png',
      ambientSprite: 'assets/overlays/sprite_star.png',
      cardFill: Color(0x40000000),
      cardBorder: Color(0xE6FFFFFF),
      textPrimary: MoodTheme.paper,
      textSecondary: MoodTheme.paperSoft,
      textFaint: MoodTheme.paperFaint,
      headerTextColor: MoodTheme.paper,
      navFill: Color(0x99000000),
      isDarkScene: true,
    ),
    // Pareshan — soft lavender, muted orchid, misty lilac.
    // Light scene: dark charcoal text on light frosted glass.
    Mood.pareshan: MoodTheme(
      meshColors: <Color>[
        Color(0xFFE5D9F2),
        Color(0xFFC5B3E6),
        Color(0xFFA28EC7),
        Color(0xFFD5C6EC),
      ],
      gradientTop: Color(0xFFE5D9F2),
      gradientMiddle: Color(0xFFC5B3E6),
      gradientBottom: Color(0xFFA28EC7),
      blobOne: Color(0xFFBFA8E0),
      blobTwo: Color(0xFF8F7BB8),
      orbBase: Color(0xFF8B6FC0),
      orbGlow: Color(0xFFC9B3EA),
      accent: Color(0xFF7A5FB8),
      ambientOverlay: 'assets/overlays/fog_bank.png',
      cardFill: Color(0x47FFFFFF),
      cardBorder: Color(0xBFFFFFFF),
      textPrimary: MoodTheme.ink,
      textSecondary: MoodTheme.inkSoft,
      textFaint: MoodTheme.inkFaint,
      headerTextColor: MoodTheme.ink,
      navFill: Color(0x99FFFFFF),
      isDarkScene: false,
    ),
    // Pur-Sukoon — soft blush pink, pastel rose, creamy peach.
    // Light scene: dark charcoal text on light frosted glass.
    Mood.purSukoon: MoodTheme(
      meshColors: <Color>[
        Color(0xFFF8E1E7),
        Color(0xFFE8C1CE),
        Color(0xFFD4A3B5),
        Color(0xFFEFD2DC),
      ],
      gradientTop: Color(0xFFF8E1E7),
      gradientMiddle: Color(0xFFE8C1CE),
      gradientBottom: Color(0xFFD4A3B5),
      blobOne: Color(0xFFE3A8BC),
      blobTwo: Color(0xFFC49BB0),
      orbBase: Color(0xFFC97B96),
      orbGlow: Color(0xFFE8B4C4),
      accent: Color(0xFFA85A70),
      ambientOverlay: 'assets/overlays/sakura_branch.png',
      ambientSprite: 'assets/overlays/sprite_petal.png',
      cardFill: Color(0x47FFFFFF),
      cardBorder: Color(0xBFFFFFFF),
      textPrimary: MoodTheme.ink,
      textSecondary: MoodTheme.inkSoft,
      textFaint: MoodTheme.inkFaint,
      headerTextColor: MoodTheme.ink,
      navFill: Color(0x99FFFFFF),
      isDarkScene: false,
    ),
  };
}

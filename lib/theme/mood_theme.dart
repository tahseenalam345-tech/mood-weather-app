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
/// v4.4 — Thaka Hua is a real-time GPU cosmos: a fragment shader
/// (`shaders/cosmos_night.frag`) paints the deep obsidian sky, so
/// the mesh gradient is now its static obsidian twin (#04040A /
/// #120E24 / #1E173B) and the moon is a small realistic crescent
/// (`moon_crescent_3d.png`) plus a distant ringed planet
/// (`planet_rings.png`, [ambientPlanet]). The cartoon star sprites
/// are gone — the stars are procedural inside the shader. The
/// weather pill and bottom nav use dark-obsidian frosted glass
/// (black 0.35 + 1px white 0.22 specular border, [chipFill] /
/// [chipBorder] / [navBorder]) on the Thaka scene only.
///
/// v4.5 — Ghussa is a real-time GPU volcanic storm
/// (`shaders/ghussa_storm.frag`): dark crimson-charcoal sky
/// (#140709 / #2B0C10 / #591618), fast diagonal wind and smoke,
/// a molten fire glow rising from the bottom edge, and
/// procedural golden-orange embers — no static flame PNG, no
/// ember sprite. The second dark scene: white text on
/// dark-obsidian glass, with a SOLID (black 0.60) bottom nav so
/// the fire glow stays behind the bar.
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
    this.ambientPlanet,
    required this.cardFill,
    required this.cardBorder,
    required this.chipFill,
    required this.chipBorder,
    required this.textPrimary,
    required this.textSecondary,
    required this.textFaint,
    required this.headerTextColor,
    required this.navFill,
    required this.navBorder,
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
  /// rising embers (Ghussa), drifting petals (Pur-Sukoon). Null
  /// for Khush (the sun glow and golden bokeh are pure gradients),
  /// Udaas (v4.3 — the rain is a CustomPainter field, the old
  /// sprite was too faint to see), Pareshan (the fog itself
  /// drifts), and Thaka Hua (v4.4 — the stars are procedural
  /// inside the cosmos shader, zero icons).
  final String? ambientSprite;

  /// Distant ringed planet for Thaka Hua (v4.4 — a realistic 3D
  /// transparent PNG, `planet_rings.png`, rendered near the
  /// upper-right horizon at ~25% opacity for depth). Null for
  /// every other mood.
  final String? ambientPlanet;

  /// Frosted-glass card fill and border. Light scenes: white
  /// 0.28 fill, white 0.75 border. Dark scene: black 0.25 fill,
  /// white 0.90 specular border.
  final Color cardFill;
  final Color cardBorder;

  /// Frosted-glass fill and border of the live-weather pill
  /// (v4.4). Light scenes match the cards (white 0.28 fill,
  /// white 0.75 border). Thaka Hua uses dark-obsidian glass:
  /// black 0.35 fill + 1px crisp white 0.22 specular border, so
  /// the deep space background shines through cleanly.
  final Color chipFill;
  final Color chipBorder;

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
  /// v4.4 — Thaka Hua uses black 0.35 instead, so the deep space
  /// background shines through cleanly.
  final Color navFill;

  /// Top border of the bottom navigation bar (v4.4). Light
  /// scenes match the card border (white 0.75); Thaka Hua uses a
  /// 1px crisp white 0.22 specular border over the obsidian sky.
  final Color navBorder;

  /// True for the two dark scenes (Thaka Hua's deep twilight
  /// and Ghussa's volcanic storm) — white text + dark glass
  /// apply. False for the four bright pastel scenes.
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
      ambientPlanet: t < 0.5 ? a.ambientPlanet : b.ambientPlanet,
      cardFill: Color.lerp(a.cardFill, b.cardFill, t)!,
      cardBorder: Color.lerp(a.cardBorder, b.cardBorder, t)!,
      chipFill: Color.lerp(a.chipFill, b.chipFill, t)!,
      chipBorder: Color.lerp(a.chipBorder, b.chipBorder, t)!,
      textPrimary: Color.lerp(a.textPrimary, b.textPrimary, t)!,
      textSecondary: Color.lerp(a.textSecondary, b.textSecondary, t)!,
      textFaint: Color.lerp(a.textFaint, b.textFaint, t)!,
      headerTextColor:
          Color.lerp(a.headerTextColor, b.headerTextColor, t)!,
      navFill: Color.lerp(a.navFill, b.navFill, t)!,
      navBorder: Color.lerp(a.navBorder, b.navBorder, t)!,
      isDarkScene: t < 0.5 ? a.isDarkScene : b.isDarkScene,
    );
  }

  static const Map<Mood, MoodTheme> byMood = {
    // Khush — cinematic morning sunrise (v4.10.1 horizon fix).
    // The sky is a real-time GPU fragment shader
    // (`shaders/khush_sunrise.frag`): warm dawn
    // (#6B4E71 -> #B56E7A -> #F2A679 -> #FAD2A8) with two
    // distant rolling ridges high up (horizon y 0.34–0.38,
    // behind the orb, never below the weather pill), a small
    // distant sun in the valley, upward sunbeams, dust motes
    // and tiny high birds — the mountain bases dissolve into
    // golden-peach mist (#F7C5A8 -> #FDE4D2) below. The mesh
    // gradient below is the shader's static twin, so the
    // fallback (shader unavailable) is the same dawn, never
    // the old flat pale peach. The top of the scene is warm
    // lavender-rose, so the header text is soft warm ivory
    // (#FFF8F0) with a subtle drop shadow; the rest of the
    // screen keeps dark ink on the light creamy peach below.
    Mood.khush: MoodTheme(
      meshColors: <Color>[
        Color(0xFF6B4E71),
        Color(0xFFB56E7A),
        Color(0xFFF2A679),
        Color(0xFFFAD2A8),
      ],
      gradientTop: Color(0xFF6B4E71),
      gradientMiddle: Color(0xFFF2A679),
      gradientBottom: Color(0xFFFDE4D2),
      blobOne: Color(0xFFFFC98A),
      blobTwo: Color(0xFFD98A7A),
      orbBase: Color(0xFFF28C3C),
      orbGlow: Color(0xFFFFC46B),
      accent: Color(0xFFC96A1B),
      // v4.9 — no sun PNG and no gradient sun: the sunrise is
      // procedural inside the shader (mountains + sun + rays +
      // motes + birds).
      ambientOverlay: null,
      cardFill: Color(0x47FFFFFF),
      cardBorder: Color(0xBFFFFFFF),
      chipFill: Color(0x47FFFFFF),
      chipBorder: Color(0xBFFFFFFF),
      textPrimary: MoodTheme.ink,
      textSecondary: MoodTheme.inkSoft,
      textFaint: MoodTheme.inkFaint,
      // v4.10.1 — the dawn sky is warm lavender-rose at the
      // top, so the header text stays soft warm ivory; the
      // rest of the screen keeps dark ink on the light creamy
      // peach below.
      headerTextColor: Color(0xFFFFF8F0),
      navFill: Color(0x99FFFFFF),
      navBorder: Color(0xBFFFFFFF),
      isDarkScene: false,
    ),
    // Udaas — deep, melancholic rainy twilight (v4.10). No more
    // flat pale baby-blue: stormy charcoal-slate at the top
    // (#141B29 -> #243147), misty slate-indigo behind the liquid
    // orb (#384863), deep muted twilight blue-grey at the bottom
    // (#4E5D78 -> #2B3548). THE third dark scene: crisp soft-white
    // text (#F0F4F8) on frosted dark-slate glass (black 0.25 fill
    // + 1px white 0.22 specular border), so the whole screen feels
    // genuinely emotional, moody, and cinematic. The rain now
    // falls from *inside* the clouds (see AmbientLayer) and the
    // lightning glows from within them every 5–7 s.
    Mood.udaas: MoodTheme(
      // v4.12 — the Udaas scene is a dramatic dark stormy
      // mountain valley rendered 100% procedurally by the
      // udaas_storm shader (turbulent dark cumulonimbus clouds
      // with internal lightning, rain pouring strictly from
      // inside the clouds, a misty pine valley, and a winding
      // stream with raindrop splash ripples) — no overlay PNG
      // at all. The mesh gradient is the shader's static twin
      // (obsidian #0B1017 -> storm slate #1C2633 -> steel-grey
      // #3B4B5E -> mossy dark #0D1412), so the fallback (shader
      // unavailable) is the same dark storm valley, never the
      // old bright pastel or the v4.10 twilight sky. Text is
      // luminous off-white (#F2F6FA) with a subtle dark drop
      // shadow over the whole scene, and the cards / pill / nav
      // sit on dark frosted glass (black 0.45 + 1px white 0.22
      // specular border).
      meshColors: <Color>[
        Color(0xFF0B1017),
        Color(0xFF1C2633),
        Color(0xFF3B4B5E),
        Color(0xFF0D1412),
      ],
      gradientTop: Color(0xFF0B1017),
      gradientMiddle: Color(0xFF1C2633),
      gradientBottom: Color(0xFF0D1412),
      blobOne: Color(0xFF3B4B5E),
      blobTwo: Color(0xFF16211E),
      orbBase: Color(0xFF6C7FD6),
      orbGlow: Color(0xFF9DB4FF),
      accent: Color(0xFF8AA5D8),
      ambientOverlay: null,
      // v4.12 — no rain sprite and no cloud PNG: the rain and
      // the clouds are procedural inside the storm shader.
      ambientSprite: null,
      // v4.12 — dark frosted glass: black 0.45 fill + 1px crisp
      // white 0.22 specular border.
      cardFill: Color(0x73000000),
      cardBorder: Color(0x38FFFFFF),
      chipFill: Color(0x73000000),
      chipBorder: Color(0x38FFFFFF),
      // v4.12 — crisp luminous off-white text on the dark storm
      // valley, with a subtle dark drop shadow (home_screen /
      // mood_orb add the shadow).
      textPrimary: Color(0xFFF2F6FA),
      textSecondary: Color(0xC2F2F6FA),
      textFaint: Color(0x8CF2F6FA),
      headerTextColor: Color(0xFFF2F6FA),
      // v4.12 — dark frosted nav (black 0.45) so the storm
      // valley shines through cleanly.
      navFill: Color(0x73000000),
      navBorder: Color(0x38FFFFFF),
      isDarkScene: true,
    ),
    // Ghussa — dramatic dark volcanic storm (v4.5). The sky is a
    // real-time GPU fragment shader (`shaders/ghussa_storm.frag`):
    // deep crimson-charcoal (#140709 at the top/edges ->
    // #2B0C10 -> #591618 behind the orb), fast diagonal wind and
    // smoke, a molten fire glow rising from the bottom edge, and
    // procedural golden-orange embers whipping upward — no static
    // flame PNG, no ember sprite. THE second dark scene: crisp
    // white text (#FFFFFF / #F5E6E8) on dark-obsidian glass, so
    // the glowing fire and the center red liquid orb pop with
    // intense contrast. The mesh gradient below is the shader's
    // static twin, so the fallback (shader unavailable) is the
    // same dark storm, never the old bright pastel pink.
    Mood.ghussa: MoodTheme(
      meshColors: <Color>[
        Color(0xFF140709),
        Color(0xFF2B0C10),
        Color(0xFF591618),
        Color(0xFF1E0A0C),
      ],
      gradientTop: Color(0xFF140709),
      gradientMiddle: Color(0xFF2B0C10),
      gradientBottom: Color(0xFF591618),
      blobOne: Color(0xFF8A2A22),
      blobTwo: Color(0xFF4A2A26),
      orbBase: Color(0xFFE5484D),
      orbGlow: Color(0xFFFF6B5E),
      accent: Color(0xFFFF6B5E),
      // v4.5 — no flame PNG: the fire is procedural inside the
      // storm shader (volumetric glow + embers).
      ambientOverlay: null,
      // v4.5 — no ember sprite: the embers are procedural
      // inside the storm shader.
      ambientSprite: null,
      cardFill: Color(0x40000000),
      cardBorder: Color(0xE6FFFFFF),
      // v4.5 — dark-obsidian frosted glass for the weather pill:
      // black 0.35 fill + 1px crisp white 0.22 specular border.
      chipFill: Color(0x59000000),
      chipBorder: Color(0x38FFFFFF),
      textPrimary: MoodTheme.paper,
      textSecondary: Color(0xFFF5E6E8),
      textFaint: MoodTheme.paperFaint,
      headerTextColor: MoodTheme.paper,
      // v4.5 — the bottom nav stays SOLID frosted glass (black
      // 0.60) so the rising fire glow reads as a warm haze
      // *behind* the bar, never a wash over the icons and
      // labels.
      navFill: Color(0x99000000),
      navBorder: Color(0x38FFFFFF),
      isDarkScene: true,
    ),
    // Thaka Hua — deep obsidian cosmos (v4.4). The sky is a
    // real-time GPU fragment shader (`shaders/cosmos_night.frag`):
    // pitch obsidian black (#04040A) at the top/edges, deep
    // midnight indigo-violet (#120E24, #1E173B) behind the orb.
    // The mesh gradient below is the shader's static twin, so the
    // fallback (shader unavailable) is the same night, never the
    // old flat purple. THE dark scene: white text on
    // dark-obsidian glass, so the moon, planet and stars read
    // against the night.
    Mood.thakaHua: MoodTheme(
      meshColors: <Color>[
        Color(0xFF04040A),
        Color(0xFF120E24),
        Color(0xFF1E173B),
        Color(0xFF0B0818),
      ],
      gradientTop: Color(0xFF04040A),
      gradientMiddle: Color(0xFF120E24),
      gradientBottom: Color(0xFF1E173B),
      blobOne: Color(0xFF6E6590),
      blobTwo: Color(0xFF4A4273),
      orbBase: Color(0xFF6E6390),
      orbGlow: Color(0xFFA99BD6),
      accent: Color(0xFFB3A5E0),
      // v4.4 — a small realistic crescent moon (16% of screen
      // width, top-left below the status bar); the cartoon star
      // sprites are gone — the stars are procedural inside the
      // cosmos shader.
      ambientOverlay: 'assets/overlays/moon_crescent_3d.png',
      ambientSprite: null,
      // v4.4 — a distant ringed planet near the upper-right
      // horizon at ~25% opacity, for depth.
      ambientPlanet: 'assets/overlays/planet_rings.png',
      cardFill: Color(0x40000000),
      cardBorder: Color(0xE6FFFFFF),
      // v4.4 — dark-obsidian frosted glass for the weather pill
      // and bottom nav: black 0.35 fill + 1px crisp white 0.22
      // specular border.
      chipFill: Color(0x59000000),
      chipBorder: Color(0x38FFFFFF),
      textPrimary: MoodTheme.paper,
      textSecondary: MoodTheme.paperSoft,
      textFaint: MoodTheme.paperFaint,
      headerTextColor: MoodTheme.paper,
      navFill: Color(0x59000000),
      navBorder: Color(0x38FFFFFF),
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
      chipFill: Color(0x47FFFFFF),
      chipBorder: Color(0xBFFFFFFF),
      textPrimary: MoodTheme.ink,
      textSecondary: MoodTheme.inkSoft,
      textFaint: MoodTheme.inkFaint,
      headerTextColor: MoodTheme.ink,
      navFill: Color(0x99FFFFFF),
      navBorder: Color(0xBFFFFFFF),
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
      chipFill: Color(0x47FFFFFF),
      chipBorder: Color(0xBFFFFFFF),
      textPrimary: MoodTheme.ink,
      textSecondary: MoodTheme.inkSoft,
      textFaint: MoodTheme.inkFaint,
      headerTextColor: MoodTheme.ink,
      navFill: Color(0x99FFFFFF),
      navBorder: Color(0xBFFFFFFF),
      isDarkScene: false,
    ),
  };
}

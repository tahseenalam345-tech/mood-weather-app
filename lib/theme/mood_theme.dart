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
/// v4.13.5 — the Thaka shader is DELETED: the sky is now a
/// generated photorealistic deep cosmic night painting
/// (`assets/images/bg_thaka.webp`) with a soft silver-indigo
/// moonlit halo, ultra-fine twinkling starlight sparkles and a
/// shooting star every ~6 s. The moon/planet overlay PNGs are
/// DELETED too — the artwork already contains the crescent moon
/// and the ringed planet inside the image. The pill + nav use
/// dark-obsidian frosted glass (black 0.45 + 1px white 0.22
/// specular border) and the labels are luminous silver-white
/// (#F5F3FA).
///
/// v4.5 — Ghussa is a real-time GPU volcanic storm
/// (`shaders/ghussa_storm.frag`): dark crimson-charcoal sky
/// (#140709 / #2B0C10 / #591618), fast diagonal wind and smoke,
/// a molten fire glow rising from the bottom edge, and
/// procedural golden-orange embers — no static flame PNG, no
/// ember sprite. The second dark scene: white text on
/// dark-obsidian glass, with a SOLID (black 0.60) bottom nav so
/// the fire glow stays behind the bar.
/// v4.13.1 — the Ghussa shader is DELETED: the sky is now a
/// generated photorealistic volcanic storm-valley painting
/// (`assets/images/bg_ghussa.webp`) with a lightweight
/// rising-ember + wind-gust particle overlay. The Feeling
/// card uses dark-crimson frosted glass (black 0.45 + 1px
/// glowing orange-red border).
/// v4.13.3 — the line painters are DELETED (streak sparks,
/// wind gusts, flame tongues, hard-edged lava bands all read
/// as fake straight vertical yellow lines): the scene is now
/// the artwork + a soft lava heat pulse + drifting smoke
/// wisps only. The Feeling card fill is deepened to black
/// 0.55 so the crisp white pill text stays readable over the
/// bright lava art.
/// v4.13.4 — Pareshan is a dark scene now: the twilight fog
/// forest is a generated photorealistic painting
/// (`assets/images/bg_pareshan.webp`) with two soft drifting
/// mist layers + a dim moonlight pulse + tiny mist motes.
/// The v4.3 tiled fog-bank marquee is DELETED. Labels are
/// crisp off-white (#F4F1FA) on dark-violet frosted glass
/// (black 0.40 + 1px white 0.22).
///
/// v4.13.7 — Pur-Sukoon keeps its PERFECT top-right sakura
/// branch + drifting pink petals exactly as they are; only
/// the flat solid pale-pink background layer behind them is
/// replaced by a generated photorealistic spring valley
/// painting (`assets/images/bg_sukoon.webp`, no text, no orb,
/// no branch inside the image) breathing gently (scale 1.02
/// → 1.06 over 16 s). Text stays crisp dark charcoal/plum
/// (#2D2638) on light frosted glass.
class MoodTheme {
  /// Ink colours for text on the light pastel backgrounds — dark
  /// charcoal, as in the reference image. These are the light
  /// scene values; the dark scene (Thaka Hua) uses white.
  static const Color ink = Color(0xFF2D2638);
  static const Color inkSoft = Color(0xCC2D2638);
  static const Color inkFaint = Color(0xB82D2638);

  /// White text for the dark Thaka Hua scene.
  static const Color paper = Color(0xFFFFFFFF);
  static const Color paperSoft = Color(0xFFF5F3F7);
  static const Color paperFaint = Color(0xB8FFFFFF);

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
  /// drifts), and Thaka Hua (v4.13.5 — the stars are twinkling
  /// painter sparkles + a shooting star, zero icons).
  final String? ambientSprite;

  /// Distant ringed planet for Thaka Hua (v4.4 — a realistic 3D
  /// transparent PNG, `planet_rings.png`, rendered near the
  /// upper-right horizon at ~25% opacity for depth). v4.13.5 —
  /// DELETED: the ringed planet lives inside the generated
  /// bg_thaka.webp artwork now, so this is null for every mood.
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

  /// v1.12.1 — [accent] deepened until WHITE text on it reaches
  /// ≥4.8:1. The raw accents are pale foreground-on-dark colours
  /// (Pareshan lavender, Thaka lilac…); using them as filled
  /// button/chip backgrounds with white labels gave 1.9–2.8:1.
  /// Every filled accent surface (buttons, selected chips,
  /// FAB, switcher, calendar day) must use this, never [accent]
  /// directly. Also the right cut for chart marks drawn on a
  /// LIGHT scene's glass.
  Color get filledAccent => _deepenForWhiteText(accent);

  /// v1.12.1 — [orbBase] deepened the same way, for filled
  /// surfaces keyed to a mood's orb colour (Save button,
  /// selected tag chips, mic/play circles). Raw orbBase with
  /// white text was 2.44:1 on Khush orange.
  Color get filledOrb => _deepenForWhiteText(orbBase);

  /// v1.12.1 — destructive-action text that stays readable on
  /// both sheet colours (redAccent was 3.19:1 on the white
  /// light-scene sheet).
  Color get dangerText =>
      isDarkScene ? const Color(0xFFFF8A80) : const Color(0xFFC62828);

  /// v1.12.1 — near-opaque sheet surface for modal sheets that
  /// sit over artwork (info, share preview). The old cardFill
  /// gradient faded to 35% of itself, so Khush/Pur-Sukoon sheet
  /// text fell to ~2:1 over bright artwork patches.
  Color get sheetFill =>
      isDarkScene ? const Color(0xF21B1F32) : const Color(0xF5FFFFFF);

  static Color _deepenForWhiteText(Color color) {
    Color out = color;
    while (_contrastRatio(Colors.white, out) < 4.8) {
      out = Color.lerp(out, Colors.black, 0.08)!;
    }
    return out;
  }

  static double _contrastRatio(Color a, Color b) {
    final double la = a.computeLuminance();
    final double lb = b.computeLuminance();
    final double hi = la > lb ? la : lb;
    final double lo = la > lb ? lb : la;
    return (hi + 0.05) / (lo + 0.05);
  }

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
    // Khush — photorealistic golden sunrise (v4.13). The sky
    // is a generated painting (`assets/images/bg_khush.webp`,
    // 9:16): slate-blue dawn sky with golden-rimmed clouds,
    // glowing sun on the left horizon with golden sunbeams,
    // distant hazy mountains, warm golden valley mist, and
    // rolling sunlit green-gold meadow hills — no text, no
    // orb, no birds inside the image. It breathes with a slow
    // zoom (scale 1.03 → 1.08 over 12 s). The v4.9–v4.12.1
    // GPU sunrise shader is DELETED: its ridge masks rendered
    // as horizontal brown cut lines and its V-line birds read
    // as fake stick-birds. The mesh gradient below is the
    // artwork's static twin, so the fallback (PNG missing) is
    // the same dawn. Text is dark charcoal (#241B18) over the
    // light meadow; the header stays soft warm ivory
    // (#FFF8F0) with a subtle drop shadow over the lavender-
    // rose sky at the top.
    Mood.khush: MoodTheme(
      meshColors: <Color>[
        Color(0xFF6B4E71),
        Color(0xFFF2A679),
        Color(0xFFD99B66),
        Color(0xFFB87D56),
      ],
      gradientTop: Color(0xFF6B4E71),
      gradientMiddle: Color(0xFFF2A679),
      gradientBottom: Color(0xFFB87D56),
      blobOne: Color(0xFFFFC98A),
      blobTwo: Color(0xFFD98A7A),
      orbBase: Color(0xFFF28C3C),
      orbGlow: Color(0xFFFFC46B),
      accent: Color(0xFFA85A12),
      // v4.13 — no sun PNG and no gradient sun: the sunrise
      // is the full-screen bg_khush.webp artwork.
      ambientOverlay: null,
      cardFill: Color(0x47FFFFFF),
      cardBorder: Color(0xBFFFFFFF),
      chipFill: Color(0x47FFFFFF),
      chipBorder: Color(0xBFFFFFFF),
      // v4.12.1 — dark charcoal text (#241B18) over the light
      // textured meadow, crisp and readable.
      textPrimary: Color(0xFF241B18),
      textSecondary: Color(0xCC241B18),
      textFaint: Color(0xB8241B18),
      // v4.10.1 — the dawn sky is warm lavender-rose at the
      // top, so the header text stays soft warm ivory; the
      // rest of the screen keeps dark charcoal on the light
      // textured meadow below.
      headerTextColor: Color(0xFFFFF8F0),
      navFill: Color(0x99FFFFFF),
      navBorder: Color(0xBFFFFFFF),
      isDarkScene: false,
    ),
    // Udaas — photorealistic dark stormy rain valley (v4.13).
    // The scene is a generated painting
    // (`assets/images/bg_udaas.webp`, 9:16): billowing dark
    // silver-grey and charcoal storm clouds filling the top
    // 35% of the sky with visible cloud texture and a faint
    // lightning glow, mist-shrouded mountains and dark
    // evergreen pine trees in the middle, and wet dark-emerald
    // mossy ground with a glistening winding rainwater stream
    // in the lower half — no text, no orb, no birds inside the
    // image. A subtle animated rain overlay falls below the
    // clouds and a soft lightning flash blooms every 4–6 s in
    // sync with the thunder clap. The v4.12–v4.12.1 GPU storm
    // shader is DELETED. The mesh gradient is the artwork's
    // static twin, so the fallback (PNG missing) is the same
    // storm valley, never pitch black. Text is luminous
    // off-white (#F2F6FA) with a subtle dark drop shadow over
    // the whole scene, and the cards / pill / nav sit on dark
    // frosted glass (black 0.45 + 1px white 0.22 specular
    // border).
    Mood.udaas: MoodTheme(
      meshColors: <Color>[
        Color(0xFF0B1017),
        Color(0xFF3A4B63),
        Color(0xFF243638),
        Color(0xFF1B292B),
      ],
      gradientTop: Color(0xFF0B1017),
      gradientMiddle: Color(0xFF3A4B63),
      gradientBottom: Color(0xFF1B292B),
      blobOne: Color(0xFF5A708C),
      blobTwo: Color(0xFF243638),
      orbBase: Color(0xFF6C7FD6),
      orbGlow: Color(0xFF9DB4FF),
      accent: Color(0xFF8AA5D8),
      ambientOverlay: null,
      // v4.13 — no rain sprite and no cloud PNG: the clouds
      // are the bg_udaas.webp artwork and the rain is a subtle
      // animated overlay below the clouds.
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
      textSecondary: Color(0xD9F2F6FA),
      textFaint: Color(0xB8F2F6FA),
      headerTextColor: Color(0xFFF2F6FA),
      // v4.12 — dark frosted nav (black 0.45) so the storm
      // valley shines through cleanly.
      navFill: Color(0x73000000),
      navBorder: Color(0x38FFFFFF),
      isDarkScene: true,
    ),
    // Ghussa — dramatic dark volcanic storm valley (v4.13.1).
    // The sky is a generated photorealistic painting
    // (`assets/images/bg_ghussa.webp`, 9:16): turbulent dark
    // crimson/charcoal storm clouds lit from below by fiery
    // magma light, rugged obsidian cliffs with wind-blown
    // smoke, glowing molten lava cracks at the bottom. The
    // v4.5 GPU storm shader is DELETED. The mesh gradient
    // below is the artwork's static twin (dark crimson top,
    // lava ember tone at the bottom), so the fallback (PNG
    // not yet placed) is the same dark storm, never the old
    // bright pastel pink. Crisp white text (#FFFFFF /
    // #F5E6E8) on dark-crimson frosted glass, so the glowing
    // lava and the center red liquid orb pop with intense
    // contrast.
    Mood.ghussa: MoodTheme(
      meshColors: <Color>[
        Color(0xFF140709),
        Color(0xFF2B0C10),
        Color(0xFF591618),
        Color(0xFF7A2415),
      ],
      gradientTop: Color(0xFF140709),
      gradientMiddle: Color(0xFF2B0C10),
      gradientBottom: Color(0xFF591618),
      blobOne: Color(0xFF8A2A22),
      blobTwo: Color(0xFF4A2A26),
      orbBase: Color(0xFFE5484D),
      orbGlow: Color(0xFFFF6B5E),
      accent: Color(0xFFFF6B5E),
      // v4.13.1 — no flame PNG and no ember sprite: the fire
      // is the generated artwork + a soft heat pulse and
      // drifting smoke (v4.13.3 — the ember / streak / flame
      // painters are deleted, they read as fake lines).
      ambientOverlay: null,
      // v4.13.1 — no ember sprite: the fire is the artwork +
      // soft overlays, not sprites.
      ambientSprite: null,
      cardFill: Color(0x8C000000),
      cardBorder: Color(0xCCFF6B4A),
      // v4.13.1 — dark-crimson frosted glass for the weather
      // pill and the "Feeling: Ghussa" card: 1px glowing
      // orange-red border. v4.13.3 — fill deepened to black
      // 0.55 so the crisp white (#FFFFFF) pill text stays
      // readable over the bright lava artwork.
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
    // Thaka Hua — photorealistic deep cosmic night (v4.13.5).
    // The sky is a generated painting (`assets/images/
    // bg_thaka.webp`): pitch obsidian black (#04040A) at the
    // top/edges, deep midnight indigo-violet (#120E24, #1E173B)
    // behind the orb, with a soft violet-blue nebula. The mesh
    // gradient below is the artwork's static twin, so the
    // fallback (PNG missing) is the same night, never the old
    // flat purple. THE dark scene: luminous silver-white
    // (#F5F3FA) text on dark-obsidian glass, so the moon,
    // planet and stars read against the night. The v4.4 GPU
    // cosmos shader is DELETED, and the moon/planet overlay
    // PNGs are DELETED too — the artwork already contains
    // them inside the image.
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
      // v4.13.5 — no overlay PNG anymore: the crescent moon
      // and the ringed planet live inside the generated
      // bg_thaka.webp artwork. No cartoon star sprite either —
      // the stars are twinkling painter sparkles + a shooting
      // star.
      ambientOverlay: null,
      ambientSprite: null,
      ambientPlanet: null,
      cardFill: Color(0x40000000),
      cardBorder: Color(0xE6FFFFFF),
      // v4.13.5 — dark-obsidian frosted glass for the weather
      // pill and bottom nav: black 0.45 fill + 1px crisp white
      // 0.22 specular border.
      chipFill: Color(0x73000000),
      chipBorder: Color(0x38FFFFFF),
      textPrimary: Color(0xFFF5F3FA),
      textSecondary: Color(0xD9F5F3FA),
      textFaint: Color(0xB8F5F3FA),
      headerTextColor: Color(0xFFF5F3FA),
      navFill: Color(0x73000000),
      navBorder: Color(0x38FFFFFF),
      isDarkScene: true,
    ),
    // Pareshan — twilight fog forest (v4.13.4).
    // Dark scene now: deep slate-indigo / muted lavender dusk
    // matching the generated bg_pareshan.webp artwork. Crisp
    // off-white (#F4F1FA) text on dark-violet frosted glass
    // (black 0.40 + 1px white 0.22). The v4.3 tiled fog-bank
    // marquee is DELETED — no ambientOverlay PNG anymore.
    Mood.pareshan: MoodTheme(
      meshColors: <Color>[
        Color(0xFF1E1B33),
        Color(0xFF3A3357),
        Color(0xFF6B5B8A),
        Color(0xFF2A2547),
      ],
      gradientTop: Color(0xFF1E1B33),
      gradientMiddle: Color(0xFF3A3357),
      gradientBottom: Color(0xFF2A2547),
      blobOne: Color(0xFF6B5B8A),
      blobTwo: Color(0xFF4A3F6E),
      orbBase: Color(0xFF8B6FC0),
      orbGlow: Color(0xFFC9B3EA),
      accent: Color(0xFFC9B3EA),
      cardFill: Color(0x66000000),
      cardBorder: Color(0x38FFFFFF),
      chipFill: Color(0x66000000),
      chipBorder: Color(0x38FFFFFF),
      textPrimary: Color(0xFFF4F1FA),
      textSecondary: Color(0xD9F4F1FA),
      textFaint: Color(0xB8F4F1FA),
      headerTextColor: Color(0xFFF4F1FA),
      navFill: Color(0x66000000),
      navBorder: Color(0x38FFFFFF),
      isDarkScene: true,
    ),
    // Pur-Sukoon — soft blush pink, pastel rose, misted lavender,
    // soft sage meadow (v4.13.7 — the fallback mesh now matches
    // the generated bg_sukoon.webp spring valley artwork).
    // Light scene: dark charcoal text on light frosted glass.
    Mood.purSukoon: MoodTheme(
      meshColors: <Color>[
        Color(0xFFF9E6E9),
        Color(0xFFEFC9D6),
        Color(0xFFCDB6D8),
        Color(0xFFDCE7D2),
      ],
      gradientTop: Color(0xFFF9E6E9),
      gradientMiddle: Color(0xFFEFC9D6),
      gradientBottom: Color(0xFFDCE7D2),
      blobOne: Color(0xFFE8B4C8),
      blobTwo: Color(0xFFBFA8D6),
      orbBase: Color(0xFFC97B96),
      orbGlow: Color(0xFFE8B4C4),
      accent: Color(0xFF8F4359),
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

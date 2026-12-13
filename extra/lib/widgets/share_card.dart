import 'package:material_ui/material_ui.dart';

import '../data/mood_quotes.dart';
import '../models/mood.dart';
import '../services/weather_service.dart';
import '../theme/app_fonts.dart';
import '../theme/mood_theme.dart';
import 'mood_orb.dart';
import 'weather_condition_icon.dart';

const List<String> _monthNames = <String>[
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'May',
  'Jun',
  'Jul',
  'Aug',
  'Sep',
  'Oct',
  'Nov',
  'Dec',
];

/// Fixed export size of the Home mood card: 360x640 renders to
/// 1080x1920 at pixelRatio 3.0 — a full story-size share.
const double kShareCardWidth = 360;
const double kShareCardHeight = 640;

/// Fixed export size of the report summary card: taller than the
/// mood card (stats + top moods + insight + quote).
const double kReportCardWidth = 360;
const double kReportCardHeight = 720;

/// 'Dec 11' style date for the header pill.
String shareCardDateLabel(DateTime now) =>
    '${_monthNames[now.month - 1]} ${now.day}';

/// Asset path for a mood's full-screen atmospheric artwork
/// (`bg_<mood>.webp`). The PNGs are delivered by ZIP and are NOT
/// on GitHub — a fresh pull has no file, so every use goes through
/// an errorBuilder that falls back to the mood's mesh gradient.
/// Never a crash, never a blank card.
String shareCardBgAsset(Mood mood) {
  switch (mood) {
    case Mood.khush:
      return 'assets/images/bg_khush.webp';
    case Mood.udaas:
      return 'assets/images/bg_udaas.webp';
    case Mood.ghussa:
      return 'assets/images/bg_ghussa.webp';
    case Mood.thakaHua:
      return 'assets/images/bg_thaka.webp';
    case Mood.pareshan:
      return 'assets/images/bg_pareshan.webp';
    case Mood.purSukoon:
      return 'assets/images/bg_sukoon.webp';
  }
}

const Shadow _photoTextShadow = Shadow(
  color: Color(0x66000000),
  blurRadius: 8,
  offset: Offset(0, 2),
);

/// The shared scaffold for every shareable card (v1.4.0): the real
/// mood artwork as the background (mesh-gradient fallback when the
/// ZIP-delivered PNG is not placed yet), a vignette so text stays
/// readable on every artwork, the real app logo + "Mood Weather"
/// header with the date & city pill, the real glossy 3D liquid
/// orb, the mood name, an optional weather pill, the caller's
/// frosted-glass panel, and the "Tracked with Mood Weather"
/// watermark pill at the bottom.
///
/// The frame is a fixed-size widget (360 wide) so the live preview
/// and the pixelRatio 3.0 export render exactly the same card.
class ShareCardFrame extends StatelessWidget {
  const ShareCardFrame({
    super.key,
    required this.mood,
    required this.theme,
    required this.cityName,
    required this.panel,
    this.weatherPill,
    this.width = kShareCardWidth,
    this.height = kShareCardHeight,
  });

  final Mood mood;
  final MoodTheme theme;
  final String cityName;

  /// The frosted-glass inner panel ([ShareGlassPanel]).
  final Widget panel;

  /// Optional pill under the mood name (live weather, or the top
  /// weather pattern for the report card).
  final Widget? weatherPill;

  final double width;
  final double height;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: width,
      height: height,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(borderRadius: BorderRadius.circular(32)),
      child: Stack(
        fit: StackFit.expand,
        children: [
          // Real atmospheric artwork; mesh gradient when missing.
          Image.asset(
            shareCardBgAsset(mood),
            fit: BoxFit.cover,
            // v1.9.1 perf: decode bounded to the export size
            // (card 360x640/720 at pixelRatio 3) instead of the
            // full artwork — export stays pixel-crisp.
            cacheWidth: (width * 3).round(),
            cacheHeight: (height * 3).round(),
            filterQuality: FilterQuality.medium,
            errorBuilder: (context, _, _) => Container(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [
                    theme.gradientTop,
                    theme.gradientMiddle,
                    theme.gradientBottom,
                  ],
                  stops: const [0.0, 0.55, 1.0],
                ),
              ),
            ),
          ),
          // Vignette: a dark scrim at the top (header) and bottom
          // (panel + watermark) so white text stays readable on
          // every artwork — bright Khush sunrise included.
          Container(
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                // v1.12.1 — stronger scrim (was transparent
                // mid-card): the white mood name/subtitle sit
                // ~33% down and washed out on Khush/Pur artwork.
                colors: <Color>[
                  Color(0x73000000),
                  Color(0x61000000),
                  Color(0x4D000000),
                  Color(0x7A000000),
                ],
                stops: <double>[0.0, 0.30, 0.55, 1.0],
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 24, 24, 20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                _CardHeader(cityName: cityName),
                const SizedBox(height: 20),
                // Real glossy 3D liquid orb (all 6 are on GitHub).
                Image.asset(
                  MoodOrb.assetFor(mood),
                  width: 118,
                  height: 118,
                  fit: BoxFit.contain,
                  cacheWidth: 354,
                  cacheHeight: 354,
                  filterQuality: FilterQuality.medium,
                  errorBuilder: (context, _, _) =>
                      _FallbackOrb(mood: mood, theme: theme, size: 118),
                ),
                const SizedBox(height: 12),
                Text(
                  mood.labelRoman,
                  style: AppFonts.jakarta(
                    fontSize: 34,
                    fontWeight: FontWeight.w700,
                    color: Colors.white,
                    shadows: const <Shadow>[_photoTextShadow],
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  '${mood.labelEnglish} · ${mood.feeling}',
                  style: AppFonts.jakarta(
                    fontSize: 14,
                    color: Colors.white.withValues(alpha: 0.92),
                    shadows: const <Shadow>[_photoTextShadow],
                  ),
                ),
                if (weatherPill != null) ...[
                  const SizedBox(height: 10),
                  weatherPill!,
                ],
                const Spacer(),
                panel,
                const SizedBox(height: 14),
                const _WatermarkPill(),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Frosted-glass inner panel (v1.4.0 spec): borderRadius 24,
/// black 0.32 on dark moods / white 0.35 on light moods, 1.5px
/// white specular border.
///
/// A flat translucent fill (not BackdropFilter) on purpose: the
/// export render must look identical to the live preview, and a
/// blur over the photo reads the same visually at these opacities.
class ShareGlassPanel extends StatelessWidget {
  const ShareGlassPanel({super.key, required this.dark, required this.child});

  /// True for dark moods (Udaas, Ghussa, Thaka Hua, Pareshan).
  final bool dark;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        color: dark
            ? Colors.black.withValues(alpha: 0.42)
            : Colors.white.withValues(alpha: 0.48),
        border: Border.all(
          color: Colors.white.withValues(alpha: 0.55),
          width: 1.5,
        ),
      ),
      child: child,
    );
  }
}

/// Panel text colours: crisp off-white on the dark fill, crisp
/// dark charcoal on the light fill — the same adaptive pair the
/// Home quote card uses (v1.3.0).
Color sharePanelInk(bool dark) =>
    dark ? const Color(0xFFF8F6FC) : const Color(0xFF1E1926);

Color sharePanelSoft(bool dark) => dark
    ? Colors.white.withValues(alpha: 0.88)
    : const Color(0xFF1E1926).withValues(alpha: 0.85);

/// Weather pill for the card: clean Meteocons SVG icon + a short
/// live line such as "15° • Clear Night", or "Top pattern: Rainy"
/// on the report card.
class ShareWeatherPill extends StatelessWidget {
  const ShareWeatherPill({
    super.key,
    required this.condition,
    required this.isDay,
    required this.label,
  });

  final WeatherCondition condition;
  final bool isDay;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.48),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: Colors.white.withValues(alpha: 0.45)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          WeatherConditionIcon(
            condition: condition,
            isDay: isDay,
            size: 20,
            color: Colors.white,
          ),
          const SizedBox(width: 8),
          Text(
            label,
            style: AppFonts.jakarta(
              fontSize: 14,
              fontWeight: FontWeight.w700,
              color: Colors.white,
              shadows: const <Shadow>[_photoTextShadow],
            ),
          ),
        ],
      ),
    );
  }
}

/// The active quote inside the panel, ONE language only
/// (v1.8.0, matching Home): an Urdu couplet in script (RTL) +
/// author, or the English line in Playfair italic + author —
/// never Roman transliteration or meaning stacked underneath.
class ShareQuoteBlock extends StatelessWidget {
  const ShareQuoteBlock({
    super.key,
    required this.quote,
    required this.dark,
    this.maxLines,
  });

  final MoodQuote quote;

  /// Panel darkness — drives the adaptive text colours.
  final bool dark;

  /// Caps the English line (the report card passes 2 so the
  /// taller panel never overflows); null keeps the whole line.
  /// Urdu couplets are always their natural two lines.
  final int? maxLines;

  @override
  Widget build(BuildContext context) {
    final Color ink = sharePanelInk(dark);
    final Color soft = sharePanelSoft(dark);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (quote.hasUrdu)
          Text(
            quote.urduText!,
            textAlign: TextAlign.right,
            textDirection: TextDirection.rtl,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            // v1.5.0 — Noto Nastaliq Urdu, matching the Home
            // quote card.
            style: AppFonts.notoNastaliqUrdu(
              fontSize: 16,
              color: ink,
              height: 1.9,
            ),
          )
        else
          Text(
            '"${quote.text}"',
            maxLines: maxLines,
            overflow: maxLines == null ? null : TextOverflow.ellipsis,
            style: AppFonts.playfairItalic(
              fontSize: 15.5,
              color: ink,
              height: 1.5,
            ),
          ),
        const SizedBox(height: 6),
        Text(
          '— ${quote.author}',
          style: AppFonts.jakarta(
            fontSize: 12,
            fontWeight: FontWeight.w600,
            color: soft,
          ),
        ),
      ],
    );
  }
}

/// Header: the real 3D app logo (`assets/icon/app_icon.png` —
/// the launcher icon, on GitHub) + "Mood Weather" in Plus Jakarta
/// Sans + the date & city pill.
class _CardHeader extends StatelessWidget {
  const _CardHeader({required this.cityName});

  final String cityName;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(10),
          child: Image.asset(
            'assets/icon/app_icon.png',
            width: 36,
            height: 36,
            fit: BoxFit.cover,
            cacheWidth: 108,
            cacheHeight: 108,
            filterQuality: FilterQuality.medium,
            errorBuilder: (context, _, _) => Image.asset(
              'assets/images/hero_liquid_orb.webp',
              width: 36,
              height: 36,
              fit: BoxFit.cover,
              cacheWidth: 108,
              cacheHeight: 108,
              filterQuality: FilterQuality.medium,
              errorBuilder: (context, _, _) => Container(
                width: 36,
                height: 36,
                color: Colors.white.withValues(alpha: 0.25),
              ),
            ),
          ),
        ),
        const SizedBox(width: 10),
        Text(
          'Mood Weather',
          style: AppFonts.jakarta(
            fontSize: 17,
            fontWeight: FontWeight.w800,
            color: Colors.white,
            shadows: const <Shadow>[_photoTextShadow],
          ),
        ),
        const Spacer(),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
          decoration: BoxDecoration(
            color: Colors.black.withValues(alpha: 0.48),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: Colors.white.withValues(alpha: 0.4)),
          ),
          child: Text(
            '${shareCardDateLabel(DateTime.now())} • $cityName',
            style: AppFonts.jakarta(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: Colors.white,
              shadows: const <Shadow>[_photoTextShadow],
            ),
          ),
        ),
      ],
    );
  }
}

/// Minimalist watermark pill at the bottom of every card.
class _WatermarkPill extends StatelessWidget {
  const _WatermarkPill();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.48),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: Colors.white.withValues(alpha: 0.35)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: Image.asset(
              'assets/icon/app_icon.png',
              width: 16,
              height: 16,
              fit: BoxFit.cover,
              cacheWidth: 48,
              cacheHeight: 48,
              filterQuality: FilterQuality.medium,
              errorBuilder: (context, _, _) =>
                  const SizedBox(width: 16, height: 16),
            ),
          ),
          const SizedBox(width: 6),
          Text(
            'Tracked with Mood Weather',
            style: AppFonts.jakarta(
              fontSize: 11.5,
              fontWeight: FontWeight.w600,
              color: Colors.white,
              shadows: const <Shadow>[_photoTextShadow],
            ),
          ),
        ],
      ),
    );
  }
}

/// Gradient orb fallback when the mood's orb PNG is missing (a
/// fresh pull before the delivered files are placed).
class _FallbackOrb extends StatelessWidget {
  const _FallbackOrb({
    required this.mood,
    required this.theme,
    required this.size,
  });

  final Mood mood;
  final MoodTheme theme;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: RadialGradient(
          // v1.12.1 — filledOrb under the white glyph.
          colors: <Color>[theme.orbGlow, theme.filledOrb],
          stops: const <double>[0.25, 1.0],
        ),
        border: Border.all(color: Colors.white.withValues(alpha: 0.6)),
        boxShadow: <BoxShadow>[
          BoxShadow(
            color: theme.orbGlow.withValues(alpha: 0.5),
            blurRadius: 28,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Icon(mood.icon, color: Colors.white, size: size * 0.48),
    );
  }
}

/// The shareable Home mood card (v1.4.0 rebuild): real artwork
/// background + real 3D orb + real app logo + the ACTIVE quote
/// (the exact [MoodQuote] shown on Home) + the live weather pill.
///
/// The weather pill appears ONLY when [snapshot] is a real live
/// snapshot ([WeatherSnapshot.isLive]); a placeholder or missing
/// snapshot shows no weather line at all, so the card never
/// presents fake live data as real. [weatherLine] is the
/// unit-aware line the caller formats (e.g. "15° • Clear Night");
/// without it the card falls back to the Celsius line.
class ShareCard extends StatelessWidget {
  const ShareCard({
    super.key,
    required this.mood,
    required this.theme,
    required this.quote,
    this.snapshot,
    this.cityName,
    this.weatherLine,
  });

  final Mood mood;
  final MoodTheme theme;

  /// The active Home quote — same object the Home screen shows.
  final MoodQuote quote;
  final WeatherSnapshot? snapshot;

  /// City for the header pill; defaults to the snapshot city,
  /// else Kharian.
  final String? cityName;

  /// Preformatted weather line (unit-aware); Celsius fallback.
  final String? weatherLine;

  @override
  Widget build(BuildContext context) {
    final bool dark = theme.isDarkScene;
    final WeatherSnapshot? live = (snapshot != null && snapshot!.isLive)
        ? snapshot
        : null;
    final String city = cityName ?? live?.city ?? 'Kharian';
    final Color ink = sharePanelInk(dark);
    final Color soft = sharePanelSoft(dark);
    return ShareCardFrame(
      mood: mood,
      theme: theme,
      cityName: city,
      weatherPill: live == null
          ? null
          : ShareWeatherPill(
              condition: live.condition,
              isDay: live.isDay,
              label:
                  weatherLine ??
                  '${live.temperatureC.round()}° • ${live.condition.label}',
            ),
      panel: ShareGlassPanel(
        dark: dark,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Feeling: ${mood.labelRoman}',
              style: AppFonts.jakarta(
                fontSize: 15,
                fontWeight: FontWeight.w800,
                color: ink,
              ),
            ),
            const SizedBox(height: 10),
            ShareQuoteBlock(quote: quote, dark: dark),
            if (live != null) ...[
              const SizedBox(height: 10),
              Text(
                live.details,
                style: AppFonts.jakarta(fontSize: 12, color: soft),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

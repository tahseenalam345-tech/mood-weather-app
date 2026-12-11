import 'dart:ui';

import 'package:flutter_animate/flutter_animate.dart';
import 'package:material_ui/material_ui.dart';

import '../data/mood_quotes.dart';
import '../models/mood.dart';
import '../services/mood_log_service.dart';
import '../services/user_profile_service.dart';
import '../services/weather_service.dart';
import '../services/weekly_report.dart';
import '../theme/app_fonts.dart';
import '../theme/mood_theme.dart';
import '../widgets/forecast_strip.dart';
import '../widgets/glass_card.dart';
import '../widgets/liquid_orb_hero.dart';
import '../widgets/mood_orb.dart';
import '../widgets/placeholder_card.dart';
import '../widgets/weather_chip.dart';
import '../widgets/weekly_report_card.dart';

/// Home screen (v3) — the reference image, rebuilt with real assets.
///
/// v4.5 — compact first screen: the hero orb is 24% of the screen
/// height, the greeting / stats / quote paddings are tightened, and
/// the mood orbs are 70 px, so ALL 6 mood orbs sit above the bottom
/// navigation bar with zero scrolling on standard mobile screens.
/// The feeling card, weekly report and share button below still
/// scroll, exactly as before.
class HomeScreen extends StatelessWidget {
  const HomeScreen({
    super.key,
    required this.selected,
    required this.theme,
    required this.greeting,
    required this.quote,
    required this.snapshot,
    required this.loadingWeather,
    required this.weatherError,
    required this.forecast,
    required this.logDays,
    required this.logUnavailable,
    required this.onSelectMood,
    required this.onNextQuote,
    required this.onReloadWeather,
    required this.onOpenCitySearch,
    required this.onShare,
    this.temperatureUnit = TemperatureUnit.celsius,
  });

  final Mood selected;
  final MoodTheme theme;
  final String greeting;
  final MoodQuote quote;
  final WeatherSnapshot? snapshot;
  final bool loadingWeather;
  final bool weatherError;
  final List<ForecastDay>? forecast;
  final List<MoodLogDay>? logDays;
  final bool logUnavailable;
  final void Function(Mood mood, [Offset? origin]) onSelectMood;
  final VoidCallback onNextQuote;
  final VoidCallback onReloadWeather;
  final VoidCallback onOpenCitySearch;
  final VoidCallback onShare;

  /// Temperature unit (v1.0.0 — Settings). The Home weather pill
  /// converts its Celsius snapshot at display time only.
  final TemperatureUnit temperatureUnit;

  /// v4.12 — a subtle dark drop shadow keeps text crisp over the
  /// dark storm valley (and the other dark scenes: Thaka Hua,
  /// Ghussa). Light scenes keep plain text — a dark shadow under
  /// dark ink would look muddy.
  List<Shadow>? get _textShadow => theme.isDarkScene
      ? const <Shadow>[
          Shadow(
            color: Color(0x40000000),
            blurRadius: 6,
            offset: Offset(0, 1),
          ),
        ]
      : null;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Personalised greeting. Uses the header colour —
            // crisp white on Udaas, where the storm clouds cover
            // the top of the screen. v4.9 — a subtle drop shadow
            // keeps it crisp over the richer Khush dawn sky.
            Text(
              greeting,
              textAlign: TextAlign.center,
              style: AppFonts.jakarta(
                color: theme.headerTextColor.withValues(alpha: 0.92),
                fontSize: 16,
                fontWeight: FontWeight.w600,
                shadows: const <Shadow>[
                  Shadow(
                    color: Color(0x40000000),
                    blurRadius: 6,
                    offset: Offset(0, 1),
                  ),
                ],
              ),
            ).animate().fadeIn(duration: 500.ms),
            // v4.5 — tightened: 4 px (was 6 px).
            const SizedBox(height: 4),
            // Big 3D liquid orb hero, live-weather chip overlapping
            // its bottom-right corner. v4.5 — the hero is 24% of
            // the screen height (~203 px on a 390x844 phone).
            Center(
              child: LiquidOrbHero(
                mood: selected,
                theme: theme,
                chip: _weatherChip(),
              ),
            ),
            // Humidity + wind, only when the numbers are live, with
            // refresh + city search beside them.
            Center(
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (snapshot != null && snapshot!.isLive)
                    Flexible(
                      child: Text(
                        snapshot!.details,
                        textAlign: TextAlign.center,
                        style: AppFonts.jakarta(
                          color: theme.textFaint,
                          fontSize: 12,
                          shadows: _textShadow,
                        ),
                      ),
                    ),
                  _iconButton(
                    icon: Icons.refresh,
                    tooltip: 'Refresh live weather',
                    onPressed: loadingWeather ? null : onReloadWeather,
                  ),
                  _iconButton(
                    icon: Icons.search,
                    tooltip: 'Change city',
                    onPressed: onOpenCitySearch,
                  ),
                ],
              ),
            ),
            // v4.5 — tightened: 6 px (was 10 px).
            const SizedBox(height: 6),
            // Quote — tap for the next one (v1.3.0: frosted-glass
            // quote card, adaptive per scene — see [_QuoteCard]).
            GestureDetector(
              onTap: onNextQuote,
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 400),
                transitionBuilder: (child, animation) =>
                    FadeTransition(opacity: animation, child: child),
                child: _QuoteCard(
                  key: ValueKey<String>(quote.text),
                  quote: quote,
                  theme: theme,
                ),
              ),
            ),
            // v4.5 — tightened: 2 px (was 4 px).
            const SizedBox(height: 2),
            Text(
              'Tap the quote for another one',
              textAlign: TextAlign.center,
              style: AppFonts.jakarta(
                color: theme.textFaint,
                fontSize: 12,
                shadows: _textShadow,
              ),
            ),
            // v4.5 — tightened: 12 px (was 20 px).
            const SizedBox(height: 12),
            Text(
              'HOW ARE YOU FEELING TODAY?',
              textAlign: TextAlign.center,
              style: AppFonts.jakarta(
                color: theme.textSecondary,
                fontSize: 11,
                fontWeight: FontWeight.w600,
                letterSpacing: 1.5,
                shadows: _textShadow,
              ),
            ),
            // v4.5 — tightened: 10 px (was 16 px).
            const SizedBox(height: 10),
            // Mood selector — 6 real 3D orb PNGs, 3 x 2. v4.5 —
            // childAspectRatio 0.92 (was 0.82) with 70 px orbs,
            // so both rows + labels fit above the bottom nav.
            GridView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 3,
                mainAxisSpacing: 10,
                crossAxisSpacing: 8,
                childAspectRatio: 0.92,
              ),
              itemCount: Mood.values.length,
              itemBuilder: (context, index) {
                final mood = Mood.values[index];
                return MoodOrb(
                  mood: mood,
                  screenTheme: theme,
                  selected: mood == selected,
                  onTap: () => onSelectMood(mood),
                  onTapWithOrigin: (origin) => onSelectMood(mood, origin),
                  floatDelay: Duration(milliseconds: index * 200),
                );
              },
            ).animate().fadeIn(delay: 200.ms).slideY(
                begin: 0.05, end: 0, duration: 500.ms),
            const SizedBox(height: 20),
            // Feeling card + 7-day forecast strip (mockup).
            _feelingCard(),
            const SizedBox(height: 16),
            // Weekly report — real shares of logged days (Phase 5).
            _weeklyReportSection(),
            const SizedBox(height: 16),
            // Share button (Phase 4): renders the mood card to PNG
            // and opens the platform share sheet.
            _ShareButton(
              onTap: onShare,
              accent: theme.accent,
              theme: theme,
            ),
            const SizedBox(height: 24),
          ],
        ),
      ),
    );
  }

  /// "Feeling: (mood) — (feeling)" card with the 7-day forecast
  /// strip underneath, as in the mockup. The strip hides when the
  /// forecast could not be loaded (never faked).
  Widget _feelingCard() {
    return GlassCard(
      accent: theme.accent,
      theme: theme,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Feeling: ${selected.labelRoman} — ${selected.feeling}',
            textAlign: TextAlign.center,
            style: AppFonts.jakarta(
              color: theme.textPrimary,
              fontSize: 14,
              fontWeight: FontWeight.w700,
              shadows: _textShadow,
            ),
          ),
          const SizedBox(height: 14),
          if (forecast != null && forecast!.isNotEmpty)
            ForecastStrip(days: forecast!, accent: theme.accent)
          else
            Text(
              'The 7-day forecast could not be loaded.',
              textAlign: TextAlign.center,
              style: AppFonts.jakarta(
                color: theme.textSecondary,
                fontSize: 13,
                shadows: _textShadow,
              ),
            ),
        ],
      ),
    );
  }

  /// Weekly report section: the real report once the log is loaded,
  /// matching the log section's loading / unavailable states.
  Widget _weeklyReportSection() {
    if (logDays != null) {
      return WeeklyReportCard(
        report: WeeklyReport(logDays!),
        accent: theme.accent,
        theme: theme,
      );
    }
    if (logUnavailable) {
      return PlaceholderCard(
        icon: Icons.bar_chart_outlined,
        title: 'WEEKLY REPORT',
        message:
            'The weekly report needs the mood log, which could not be '
            'opened on this device.',
        theme: theme,
      );
    }
    return PlaceholderCard(
      icon: Icons.bar_chart_outlined,
      title: 'WEEKLY REPORT',
      message: 'Opening your mood log…',
      theme: theme,
    );
  }

  /// Chip for the current weather state: loading placeholder, live
  /// snapshot, or the honest unavailable state.
  Widget _weatherChip() {
    if (snapshot != null) {
      return WeatherChip(
        snapshot: snapshot!,
        theme: theme,
        temperatureUnit: temperatureUnit,
      );
    }
    if (weatherError) {
      return WeatherUnavailableChip(onRetry: onReloadWeather, theme: theme);
    }
    // Loading: an hourglass — never a made-up temperature or city.
    return WeatherLoadingChip(theme: theme);
  }

  Widget _iconButton({
    required IconData icon,
    required String tooltip,
    required VoidCallback? onPressed,
  }) {
    // v4.5 — compact 32 px buttons (was the 48 px default), so
    // the weather stats row stays slim and the orbs fit above
    // the bottom nav.
    return IconButton(
      icon: Icon(icon, color: theme.textPrimary, size: 20),
      tooltip: tooltip,
      onPressed: onPressed,
      padding: const EdgeInsets.all(4),
      constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
    );
  }
}

/// Glossy liquid-glass share pill (v3 spec: borderRadius 40, share
/// icon, "Share Mood & Weather Card", right chevron). Tapping it
/// renders the mood card to PNG and opens the platform share sheet.
class _ShareButton extends StatelessWidget {
  const _ShareButton({
    required this.onTap,
    required this.accent,
    required this.theme,
  });

  final VoidCallback onTap;

  /// Active mood's accent colour (v3.1) — share pill border tint.
  final Color accent;

  /// Active mood's theme (v4) — adaptive text + glass.
  final MoodTheme theme;

  /// v4.12 — same dark-scene drop shadow as the home screen
  /// texts, so the share label stays crisp over the dark storm
  /// valley (and the other dark scenes).
  List<Shadow>? get _textShadow => theme.isDarkScene
      ? const <Shadow>[
          Shadow(
            color: Color(0x40000000),
            blurRadius: 6,
            offset: Offset(0, 1),
          ),
        ]
      : null;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: GlassCard(
        borderRadius: 40,
        accent: accent,
        theme: theme,
        padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 20),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.share_outlined,
                color: theme.textPrimary, size: 20),
            const SizedBox(width: 10),
            // Flexible + ellipsis (v4.5): on a narrow screen
            // (or with a large system font) the label must
            // shrink instead of overflowing the pill.
            Flexible(
              child: Text(
                'Share Mood & Weather Card',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppFonts.jakarta(
                  color: theme.textPrimary,
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                  shadows: _textShadow,
                ),
              ),
            ),
            const SizedBox(width: 4),
            Icon(Icons.chevron_right,
                color: theme.textPrimary, size: 20),
          ],
        ),
      ),
    );
  }
}

/// Frosted-glass quote card (v1.3.0).
///
/// `ClipRRect` borderRadius 18 + `BackdropFilter` blur (sigma 16).
/// Bright scenes (Khush, Pur-Sukoon) get warm white glass
/// (white 0.45) with dark charcoal text (#1E1926); dark scenes
/// (Udaas, Ghussa, Thaka Hua, Pareshan) get dark glass
/// (black 0.38) with off-white text (#F8F6FC) — every word and
/// the author name stay 100% readable on every mood.
///
/// Urdu couplets show the Urdu-script line first (RTL — the
/// system font fallback renders the script, no font dependency),
/// then the Roman Urdu line, then the short English meaning.
class _QuoteCard extends StatelessWidget {
  const _QuoteCard({super.key, required this.quote, required this.theme});

  final MoodQuote quote;
  final MoodTheme theme;

  @override
  Widget build(BuildContext context) {
    final bool bright = !theme.isDarkScene;
    final Color textColor = bright
        ? const Color(0xFF1E1926)
        : const Color(0xFFF8F6FC);
    final Color fill = bright
        ? Colors.white.withValues(alpha: 0.45)
        : Colors.black.withValues(alpha: 0.38);
    final Color border = bright
        ? Colors.white.withValues(alpha: 0.55)
        : Colors.white.withValues(alpha: 0.25);

    return ClipRRect(
      borderRadius: BorderRadius.circular(18),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 16, sigmaY: 16),
        child: Container(
          padding:
              const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
          decoration: BoxDecoration(
            color: fill,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: border, width: 1),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (quote.hasUrdu)
                Text(
                  quote.urduText!,
                  textAlign: TextAlign.center,
                  textDirection: TextDirection.rtl,
                  style: AppFonts.jakarta(
                    color: textColor,
                    fontSize: 17,
                    height: 1.7,
                  ),
                ),
              if (quote.hasUrdu) const SizedBox(height: 8),
              Text(
                '"${quote.text}"',
                textAlign: TextAlign.center,
                style: AppFonts.playfairItalic(
                  color: textColor,
                  fontSize: 17,
                  height: 1.4,
                ),
              ),
              if (quote.meaning != null) ...[
                const SizedBox(height: 6),
                Text(
                  quote.meaning!,
                  textAlign: TextAlign.center,
                  style: AppFonts.jakarta(
                    color: textColor.withValues(alpha: 0.78),
                    fontSize: 12.5,
                    height: 1.4,
                  ),
                ),
              ],
              const SizedBox(height: 8),
              Text(
                '— ${quote.author}',
                textAlign: TextAlign.center,
                style: AppFonts.jakarta(
                  color: textColor.withValues(alpha: 0.85),
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  letterSpacing: 0.5,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

import 'package:flutter_animate/flutter_animate.dart';
import 'package:material_ui/material_ui.dart';

import '../models/mood.dart';
import '../services/mood_log_service.dart';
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
/// The light mesh background, the big 3D liquid orb PNG with the
/// frosted live-weather chip, the Playfair italic quote, the 6 real
/// 3D mood orb PNGs, the "Feeling" card with the 7-day forecast
/// strip, the weekly report capsule bars, and the glass share pill.
/// All state lives in [AppShell]; this widget only renders it and
/// reports taps back. Selecting a mood morphs the whole screen
/// over 600 ms (mesh colours, hero orb, ambient 3D overlays, card
/// accents). The chip shows a LIVE badge only for real API data;
/// when the API cannot be reached it says so instead of faking
/// numbers.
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
  });

  final Mood selected;
  final MoodTheme theme;
  final String greeting;
  final String quote;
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
            // the top of the screen.
            Text(
              greeting,
              textAlign: TextAlign.center,
              style: AppFonts.jakarta(
                color: theme.headerTextColor.withValues(alpha: 0.92),
                fontSize: 16,
                fontWeight: FontWeight.w600,
              ),
            ).animate().fadeIn(duration: 500.ms),
            const SizedBox(height: 6),
            // Big 3D liquid orb hero, live-weather chip overlapping
            // its bottom-right corner.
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
            const SizedBox(height: 10),
            // Quote — tap for the next one.
            GestureDetector(
              onTap: onNextQuote,
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 400),
                transitionBuilder: (child, animation) =>
                    FadeTransition(opacity: animation, child: child),
                child: Text(
                  '"$quote"',
                  key: ValueKey<String>(quote),
                  textAlign: TextAlign.center,
                  style: AppFonts.playfairItalic(
                    color: theme.textPrimary,
                    fontSize: 18,
                    height: 1.4,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 4),
            Text(
              'Tap the quote for another one',
              textAlign: TextAlign.center,
              style: AppFonts.jakarta(
                color: theme.textFaint,
                fontSize: 12,
              ),
            ),
            const SizedBox(height: 20),
            Text(
              'HOW ARE YOU FEELING TODAY?',
              textAlign: TextAlign.center,
              style: AppFonts.jakarta(
                color: theme.textSecondary,
                fontSize: 11,
                fontWeight: FontWeight.w600,
                letterSpacing: 1.5,
              ),
            ),
            const SizedBox(height: 16),
            // Mood selector — 6 real 3D orb PNGs, 3 x 2.
            GridView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 3,
                mainAxisSpacing: 10,
                crossAxisSpacing: 8,
                childAspectRatio: 0.82,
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
      return WeatherChip(snapshot: snapshot!, theme: theme);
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
    return IconButton(
      icon: Icon(icon, color: theme.textPrimary, size: 20),
      tooltip: tooltip,
      onPressed: onPressed,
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
            Text(
              'Share Mood & Weather Card',
              style: AppFonts.jakarta(
                color: theme.textPrimary,
                fontSize: 16,
                fontWeight: FontWeight.w600,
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

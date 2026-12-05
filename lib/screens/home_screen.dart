import 'package:material_ui/material_ui.dart';
import 'package:flutter_animate/flutter_animate.dart';

import '../models/mood.dart';
import '../services/mood_log_service.dart';
import '../services/weather_service.dart';
import '../services/weekly_report.dart';
import '../theme/mood_theme.dart';
import '../widgets/forecast_strip.dart';
import '../widgets/glass_card.dart';
import '../widgets/liquid_orb_hero.dart';
import '../widgets/mood_orb.dart';
import '../widgets/placeholder_card.dart';
import '../widgets/weather_chip.dart';
import '../widgets/weekly_report_card.dart';

/// Home screen (v2) — the mockup-faithful screen.
///
/// "Mood Weather" title lives in the app bar; this page is the
/// liquid hero: a big glossy orb with the live-weather chip
/// overlapping it, the quote, the 6-orb mood selector, a "Feeling"
/// card with the 7-day forecast strip, the weekly report, and the
/// share button. All state lives in [AppShell]; this widget only
/// renders it and reports taps back. Selecting a mood morphs the
/// whole liquid background (~900 ms). The chip shows a LIVE badge
/// only for real API data; when the API cannot be reached it says so
/// instead of faking numbers.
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
  final ValueChanged<Mood> onSelectMood;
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
            // Personalised greeting.
            Text(
              greeting,
              textAlign: TextAlign.center,
              style: TextStyle(
                color: theme.textPrimary.withValues(alpha: 0.92),
                fontSize: 16,
                fontWeight: FontWeight.w600,
              ),
            ).animate().fadeIn(duration: 500.ms),
            const SizedBox(height: 6),
            // Big glossy liquid orb hero, live-weather chip
            // overlapping its bottom-right corner.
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
                        style: const TextStyle(
                          color: Color(0xB3FFFFFF),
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
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 18,
                    fontStyle: FontStyle.italic,
                    height: 1.4,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 4),
            const Text(
              'Tap the quote for another one',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: Color(0xB3FFFFFF),
                fontSize: 12,
              ),
            ),
            const SizedBox(height: 20),
            const Text(
              'HOW ARE YOU FEELING TODAY?',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: Color(0xB3FFFFFF),
                fontSize: 12,
                fontWeight: FontWeight.w600,
                letterSpacing: 2.0,
              ),
            ),
            const SizedBox(height: 16),
            // Mood selector — 6 glossy orbs, 3 x 2.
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
              theme: theme,
              onTap: onShare,
            ),
            const SizedBox(height: 12),
            const Text(
              'Tap the sky for a ripple · Tilt your phone to stir the weather',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: Color(0xB3FFFFFF),
                fontSize: 12,
              ),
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
      fill: const Color(0x59FFFFFF),
      borderColor: const Color(0x80FFFFFF),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Feeling: ${selected.labelRoman} — ${selected.feeling} ☀️',
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 14,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 14),
          if (forecast != null && forecast!.isNotEmpty)
            ForecastStrip(days: forecast!)
          else
            const Text(
              'The 7-day forecast could not be loaded.',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: Color(0xE6FFFFFF),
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
      return WeeklyReportCard(report: WeeklyReport(logDays!));
    }
    if (logUnavailable) {
      return const PlaceholderCard(
        icon: Icons.bar_chart_outlined,
        title: 'WEEKLY REPORT',
        message:
            'The weekly report needs the mood log, which could not be '
            'opened on this device.',
      );
    }
    return const PlaceholderCard(
      icon: Icons.bar_chart_outlined,
      title: 'WEEKLY REPORT',
      message: 'Opening your mood log…',
    );
  }

  /// Chip for the current weather state: loading placeholder, live
  /// snapshot, or the honest unavailable state.
  Widget _weatherChip() {
    if (snapshot != null) {
      return WeatherChip(snapshot: snapshot!);
    }
    if (weatherError) {
      return WeatherUnavailableChip(onRetry: onReloadWeather);
    }
    // Loading: an hourglass — never a made-up temperature or city.
    return const WeatherLoadingChip();
  }

  Widget _iconButton({
    required IconData icon,
    required String tooltip,
    required VoidCallback? onPressed,
  }) {
    return IconButton(
      icon: Icon(icon, color: Colors.white, size: 20),
      tooltip: tooltip,
      onPressed: onPressed,
    );
  }
}

/// Glossy share pill. Tapping it renders the mood card to PNG and
/// opens the platform share sheet.
class _ShareButton extends StatelessWidget {
  const _ShareButton({required this.theme, required this.onTap});

  final MoodTheme theme;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 900),
        curve: Curves.easeInOut,
        padding: const EdgeInsets.symmetric(vertical: 16),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(28),
          gradient: LinearGradient(
            colors: [theme.orbGlow, theme.orbBase],
          ),
          border: Border.all(color: Colors.white.withValues(alpha: 0.5)),
          boxShadow: [
            BoxShadow(
              color: theme.orbGlow.withValues(alpha: 0.4),
              blurRadius: 18,
              offset: const Offset(0, 6),
            ),
          ],
        ),
        child: const Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.share_outlined, color: Colors.white, size: 20),
            SizedBox(width: 10),
            Text(
              'Share Mood & Weather Card',
              style: TextStyle(
                color: Colors.white,
                fontSize: 16,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

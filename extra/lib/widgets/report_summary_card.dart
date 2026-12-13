import 'package:material_ui/material_ui.dart';

import '../data/mood_quotes.dart';
import '../models/mood.dart';
import '../services/weather_service.dart';
import '../theme/app_fonts.dart';
import '../theme/mood_theme.dart';
import 'share_card.dart';

/// One mood's share in the report summary card.
class ReportTopMood {
  const ReportTopMood({
    required this.mood,
    required this.count,
    required this.share,
  });

  final Mood mood;
  final int count;

  /// Share of all entries in range, 0.0–1.0.
  final double share;
}

/// The shareable report summary card (v1.4.0 rebuild — same frame
/// as the Home mood card): the dominant mood's real artwork as the
/// background, the real 3D orb, the real app logo + date & city
/// pill, the top weather pattern pill, and a frosted-glass panel
/// with the summary stats, the top 3 moods with share bars, one
/// computed insight line, and a quote for the dominant mood.
///
/// Every number on it comes from the caller's computed analytics
/// — the card itself invents nothing. The quote is the dominant
/// mood's first library quote (deterministic, real, attributed).
class ReportSummaryCard extends StatelessWidget {
  const ReportSummaryCard({
    super.key,
    required this.dominantMood,
    required this.summaryTitle,
    required this.totalEntries,
    required this.streak,
    required this.averageIntensity,
    required this.topMoods,
    required this.insightLine,
    required this.quote,
    this.cityName,
    this.topWeatherLabel,
    this.topWeatherCondition,
    this.topWeatherIsDay = true,
  });

  /// The most-logged mood in the selected range.
  final Mood dominantMood;

  /// e.g. "Weekly Mood Summary", "Monthly Mood Summary",
  /// "All-Time Mood Summary".
  final String summaryTitle;
  final int totalEntries;
  final int streak;

  /// Average intensity (1–10) across entries that have one,
  /// or null when no entry in range has an intensity.
  final double? averageIntensity;

  /// Top moods by count, most first (max 3).
  final List<ReportTopMood> topMoods;

  /// One computed insight line, or a neutral fallback line when
  /// the data is too thin for a real insight.
  final String insightLine;

  /// Quote for the dominant mood (first library quote).
  final MoodQuote quote;

  /// City for the header pill; defaults to Kharian.
  final String? cityName;

  /// Top weather pattern in range, e.g. "Rainy" — null when no
  /// entry in range has a weather snapshot.
  final String? topWeatherLabel;
  final WeatherCondition? topWeatherCondition;
  final bool topWeatherIsDay;

  @override
  Widget build(BuildContext context) {
    final MoodTheme theme = MoodTheme.byMood[dominantMood]!;
    final bool dark = theme.isDarkScene;
    final Color ink = sharePanelInk(dark);
    final Color soft = sharePanelSoft(dark);
    return ShareCardFrame(
      mood: dominantMood,
      theme: theme,
      cityName: cityName ?? 'Kharian',
      height: kReportCardHeight,
      weatherPill: topWeatherLabel == null || topWeatherCondition == null
          ? null
          : ShareWeatherPill(
              condition: topWeatherCondition!,
              isDay: topWeatherIsDay,
              label: 'Top pattern: $topWeatherLabel',
            ),
      panel: ShareGlassPanel(
        dark: dark,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              summaryTitle,
              style: AppFonts.jakarta(
                fontSize: 15,
                fontWeight: FontWeight.w800,
                color: ink,
              ),
            ),
            const SizedBox(height: 12),
            // Stat row: entries / streak / avg intensity.
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                _Stat(
                  value: '$totalEntries',
                  label: totalEntries == 1 ? 'entry' : 'entries',
                  dark: dark,
                ),
                const SizedBox(width: 26),
                _Stat(value: '$streak', label: 'day streak', dark: dark),
                const SizedBox(width: 26),
                _Stat(
                  value: averageIntensity == null
                      ? '—'
                      : averageIntensity!.toStringAsFixed(1),
                  label: 'avg intensity',
                  dark: dark,
                ),
              ],
            ),
            const SizedBox(height: 14),
            // Top moods with share bars.
            ...topMoods.map((ReportTopMood top) {
              final MoodTheme moodTheme = MoodTheme.byMood[top.mood]!;
              final double pctValue = top.share * 100;
              final String pct = pctValue.toStringAsFixed(
                pctValue % 1 == 0 ? 0 : 1,
              );
              return Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          top.mood.labelRoman,
                          style: AppFonts.jakarta(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                            color: ink,
                          ),
                        ),
                        Text(
                          '$pct% · ${top.count}',
                          style: AppFonts.jakarta(fontSize: 13, color: soft),
                        ),
                      ],
                    ),
                    const SizedBox(height: 5),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(4),
                      child: LinearProgressIndicator(
                        value: top.share.clamp(0.0, 1.0),
                        minHeight: 7,
                        // v1.12.1 — light panel: ink track +
                        // deepened filledAccent bar (white 0.25
                        // track / raw accent washed out); dark
                        // panel keeps white track + bright accent.
                        backgroundColor: dark
                            ? Colors.white.withValues(alpha: 0.25)
                            : ink.withValues(alpha: 0.15),
                        valueColor: AlwaysStoppedAnimation<Color>(
                          dark ? moodTheme.accent : moodTheme.filledAccent,
                        ),
                      ),
                    ),
                  ],
                ),
              );
            }),
            const SizedBox(height: 6),
            Text(
              insightLine,
              textAlign: TextAlign.center,
              style: AppFonts.playfairItalic(
                fontSize: 14,
                color: ink,
                height: 1.45,
              ),
            ),
            const SizedBox(height: 10),
            ShareQuoteBlock(quote: quote, dark: dark, maxLines: 2),
          ],
        ),
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat({required this.value, required this.label, required this.dark});

  final String value;
  final String label;
  final bool dark;

  @override
  Widget build(BuildContext context) {
    final Color ink = sharePanelInk(dark);
    final Color soft = sharePanelSoft(dark);
    return Column(
      children: [
        Text(
          value,
          style: AppFonts.jakarta(
            fontSize: 22,
            fontWeight: FontWeight.w700,
            color: ink,
          ),
        ),
        const SizedBox(height: 2),
        Text(label, style: AppFonts.jakarta(fontSize: 11, color: soft)),
      ],
    );
  }
}

import 'package:material_ui/material_ui.dart';

import '../models/mood.dart';
import '../services/weekly_report.dart';
import '../theme/app_fonts.dart';
import '../theme/mood_theme.dart';
import 'glass_card.dart';

/// Weekly mood report (v3 — the reference's glossy capsule bars).
///
/// Each logged mood as a share of the week's logged days: a weather
/// icon, the "Sunny 60%" label, and a glossy capsule progress bar
/// (the mood's orange-coral / violet-purple gradient fill with an
/// inner white highlight, percentage inside the bar). A week with no
/// entries shows an honest empty state — never zeros dressed up as
/// data.
///
/// v3.1: [accent] is the active mood's accent colour. The card's
/// border tints with it, and every progress bar's gradient starts
/// from it (ending in the row mood's own orb colour, so each bar
/// keeps its identity while the card visibly belongs to the
/// current mood).
///
/// v4: pass [theme] (the active mood's [MoodTheme]) and the card's
/// text adapts to the background — white on the dark scenes,
/// dark charcoal ink on the light ones. Without a theme the text
/// stays the v3 dark ink (used by standalone tests).
class WeeklyReportCard extends StatelessWidget {
  const WeeklyReportCard({
    super.key,
    required this.report,
    required this.accent,
    this.title = 'WEEKLY REPORT',
    this.theme,
  });

  final WeeklyReport report;

  /// Active mood's accent colour (v3.1) — card border, bar tint.
  final Color accent;

  /// Header text — 'WEEKLY REPORT' on Home, 'LAST 30 DAYS' on the
  /// Report page's second card.
  final String title;

  /// Active mood's theme (v4) — drives the adaptive text + glass.
  final MoodTheme? theme;

  @override
  Widget build(BuildContext context) {
    final Color ink = theme?.textPrimary ?? MoodTheme.ink;
    final Color inkFaint = theme?.textFaint ?? MoodTheme.inkFaint;
    final Color inkSoft = theme?.textSecondary ?? MoodTheme.inkSoft;
    return GlassCard(
      frosted: false,
      accent: accent,
      theme: theme,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            title,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: AppFonts.jakarta(
              color: ink,
              fontSize: 13,
              fontWeight: FontWeight.w700,
              letterSpacing: 1.2,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            '${report.loggedDays} of ${report.days.length} days logged',
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: AppFonts.jakarta(color: inkFaint, fontSize: 12),
          ),
          const SizedBox(height: 12),
          if (report.isEmpty)
            Text(
              'No moods logged this week yet. Pick a mood each day '
              'and your week will show up here — like 60% sunny, '
              '40% rainy.',
              textAlign: TextAlign.center,
              style: AppFonts.jakarta(
                color: inkSoft,
                fontSize: 14,
                height: 1.4,
              ),
            )
          else ...[
            Text(
              report.summary,
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: AppFonts.jakarta(
                color: ink,
                fontSize: 15,
                fontWeight: FontWeight.w600,
                height: 1.4,
              ),
            ),
            const SizedBox(height: 14),
            for (final entry in report.ranked)
              _MoodShareRow(
                mood: entry.mood,
                count: entry.count,
                share: entry.share,
                accent: accent,
                theme: theme,
              ),
          ],
        ],
      ),
    );
  }
}

/// One mood's share row: weather icon, "Sunny 60%" label, glossy
/// capsule bar with the percentage inside it.
class _MoodShareRow extends StatelessWidget {
  const _MoodShareRow({
    required this.mood,
    required this.count,
    required this.share,
    required this.accent,
    this.theme,
  });

  final Mood mood;
  final int count;
  final double share;

  /// Active mood's accent colour (v3.1) — the bar gradient starts
  /// from it and ends in this row's own orb colour.
  final Color accent;

  /// Active mood's theme (v4) — drives the adaptive label text.
  final MoodTheme? theme;

  @override
  Widget build(BuildContext context) {
    final MoodTheme moodTheme = MoodTheme.byMood[mood]!;
    final pct = (share * 100).round();
    final Color ink = theme?.textPrimary ?? MoodTheme.ink;
    // v1.12.1 — deepened cuts: white % inside the capsule needs
    // filledAccent→filledOrb; the row icon deepens on light glass.
    final bool lightScene = !(theme?.isDarkScene ?? false);

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        children: [
          Icon(
            mood.icon,
            color: lightScene ? moodTheme.filledOrb : moodTheme.orbBase,
            size: 22,
          ),
          const SizedBox(width: 8),
          SizedBox(
            width: 88,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(
                '${mood.weather} $pct%',
                maxLines: 1,
                softWrap: false,
                style: AppFonts.jakarta(
                  color: ink,
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: _CapsuleBar(
              share: share,
              gradientColors: [
                theme?.filledAccent ?? accent,
                moodTheme.filledOrb,
              ],
              percentText: '$pct%',
              theme: theme,
            ),
          ),
        ],
      ),
    );
  }
}

/// Glossy capsule progress bar: translucent track, gradient fill
/// with an inner white highlight at the top, and the percentage in
/// white inside the fill (when the fill is wide enough to hold it).
class _CapsuleBar extends StatelessWidget {
  const _CapsuleBar({
    required this.share,
    required this.gradientColors,
    required this.percentText,
    this.theme,
  });

  final double share;
  final List<Color> gradientColors;
  final String percentText;

  /// Active mood's theme (v4) — the percentage outside a tiny
  /// fill uses the adaptive text colour.
  final MoodTheme? theme;

  @override
  Widget build(BuildContext context) {
    // The percentage only fits inside the fill once the bar is
    // wide enough; for tiny shares it sits outside in ink.
    final bool inside = share >= 0.18;

    final Color ink = theme?.textPrimary ?? MoodTheme.ink;
    final double textScale = MediaQuery.textScalerOf(context).scale(1);
    final Widget bar = ClipRRect(
      borderRadius: BorderRadius.circular(10),
      child: Container(
        // 20px at normal scale; grows with capped font scale so
        // the percentage inside never clips.
        height: 14 + 6 * textScale,
        // v1.12.1 — ink track (white 0.35 vanished on light glass).
        color: ink.withValues(alpha: 0.18),
        child: Align(
          alignment: Alignment.centerLeft,
          child: FractionallySizedBox(
            widthFactor: share.clamp(0.0, 1.0),
            child: Container(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(10),
                gradient: LinearGradient(colors: gradientColors),
              ),
              child: Stack(
                children: [
                  // Inner white highlight along the top of the fill.
                  Positioned(
                    top: 2,
                    left: 6,
                    right: 6,
                    child: Container(
                      height: 3,
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.45),
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                  if (inside)
                    Align(
                      alignment: Alignment.centerRight,
                      child: Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            percentText,
                            maxLines: 1,
                            softWrap: false,
                            style: AppFonts.jakarta(
                              color: Colors.white,
                              fontSize: 11,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );

    if (inside) return bar;
    return Row(
      children: [
        Expanded(child: bar),
        const SizedBox(width: 6),
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            percentText,
            maxLines: 1,
            softWrap: false,
            style: AppFonts.jakarta(
              color: theme?.textPrimary ?? MoodTheme.ink,
              fontSize: 12,
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
      ],
    );
  }
}

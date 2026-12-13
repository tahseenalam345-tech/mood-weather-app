import 'package:material_ui/material_ui.dart';

import '../services/mood_log_service.dart';
import '../theme/app_fonts.dart';
import '../theme/mood_theme.dart';
import 'glass_card.dart';

/// Last-7-days mood log (v3 — the reference's white pills).
///
/// The card holds 7 white pill-shaped mini-cards (white 0.55, soft
/// shadow), each with the logged mood's coloured weather icon,
/// weekday and date. Days with no entry show a faint hollow circle
/// — empty, never faked. Today gets a brighter ring in the active
/// mood's accent colour (v3.1).
class MoodLogCard extends StatelessWidget {
  const MoodLogCard({
    super.key,
    required this.days,
    required this.accent,
    this.theme,
  });

  /// The days to show, oldest first (usually the last 7).
  final List<MoodLogDay> days;

  /// Active mood's accent colour (v3.1) — today ring, card border.
  final Color accent;

  /// Active mood's theme (v4) — drives the adaptive header text +
  /// glass. The day pills themselves stay opaque white with dark
  /// text on every scene, so they need no theme.
  final MoodTheme? theme;

  static const List<String> _weekdayLabels = [
    'Mon',
    'Tue',
    'Wed',
    'Thu',
    'Fri',
    'Sat',
    'Sun',
  ];

  @override
  Widget build(BuildContext context) {
    final today = MoodLogService.dayOf(DateTime.now());
    final loggedDays = days.where((d) => d.mood != null).length;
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
            'MOOD LOG — THIS WEEK',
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
            '$loggedDays/${days.length} days logged',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: AppFonts.jakarta(color: inkFaint, fontSize: 12),
          ),
          const SizedBox(height: 14),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (final day in days)
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 3),
                    child: _DayPill(
                      day: day,
                      isToday: MoodLogService.dayOf(day.date) == today,
                      accent: accent,
                      theme: theme,
                    ),
                  ),
                ),
            ],
          ),
          if (loggedDays == 0) ...[
            const SizedBox(height: 12),
            Text(
              'No moods logged yet this week — tap a mood above and '
              'it will appear here.',
              textAlign: TextAlign.center,
              style: AppFonts.jakarta(
                color: inkSoft,
                fontSize: 14,
                height: 1.4,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// One white pill mini-card: coloured weather icon, weekday, date.
class _DayPill extends StatelessWidget {
  const _DayPill({
    required this.day,
    required this.isToday,
    required this.accent,
    required this.theme,
  });

  final MoodLogDay day;
  final bool isToday;

  /// Active mood's accent colour (v3.1) — today ring.
  final Color accent;

  /// Active mood's theme (v1.12.1) — pill glass + ink colours.
  final MoodTheme? theme;

  @override
  Widget build(BuildContext context) {
    final mood = day.mood;
    final MoodTheme? moodTheme = mood != null ? MoodTheme.byMood[mood]! : null;
    final weekday = MoodLogCard._weekdayLabels[day.date.weekday - 1];
    final bool lightScene = !(theme?.isDarkScene ?? false);
    final Color ink = theme?.textPrimary ?? MoodTheme.ink;
    final Color inkSoft = theme?.textSecondary ?? MoodTheme.inkSoft;
    final Color inkFaint = theme?.textFaint ?? MoodTheme.inkFaint;
    // v1.12.1 — theme chip glass boosted +0.30 instead of the
    // hardcoded white 0.55 (dark text on a white pill clashed
    // with dark scenes; boosted glass matches the scene).
    final Color chipBase =
        theme?.chipFill ?? Colors.white.withValues(alpha: 0.55);
    final double boosted = chipBase.a + 0.30;

    return Container(
      padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 2),
      decoration: BoxDecoration(
        color: chipBase.withValues(alpha: boosted > 0.92 ? 0.92 : boosted),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: isToday
              ? (lightScene ? (theme?.filledAccent ?? accent) : accent)
              : theme?.chipBorder ?? Colors.white.withValues(alpha: 0.6),
          width: isToday ? 1.5 : 1,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.08),
            blurRadius: 6,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (mood != null)
            Icon(
              mood.icon,
              color: lightScene ? moodTheme!.filledOrb : moodTheme!.orbBase,
              size: 20,
            )
          else
            Container(
              width: 20,
              height: 20,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(color: inkFaint, width: 1.5),
              ),
            ),
          const SizedBox(height: 5),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              weekday,
              maxLines: 1,
              softWrap: false,
              style: AppFonts.jakarta(
                color: isToday ? ink : inkSoft,
                fontSize: 11,
                fontWeight: isToday ? FontWeight.w700 : FontWeight.w400,
              ),
            ),
          ),
          const SizedBox(height: 2),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              '${day.date.day}',
              maxLines: 1,
              softWrap: false,
              style: AppFonts.jakarta(
                color: ink,
                fontSize: 12,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

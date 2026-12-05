import 'package:material_ui/material_ui.dart';

import '../services/mood_log_service.dart';
import '../theme/mood_theme.dart';
import 'glass_card.dart';

/// Last-7-days mood log.
///
/// One column per day (oldest first, today last): weekday label,
/// a small orb with the logged mood's weather icon, and the day
/// number. Days with no entry show a faint hollow circle — empty,
/// never faked. Today gets a brighter ring.
class MoodLogCard extends StatelessWidget {
  const MoodLogCard({super.key, required this.days});

  /// The days to show, oldest first (usually the last 7).
  final List<MoodLogDay> days;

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

    return GlassCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.calendar_month_outlined,
                  color: Colors.white, size: 20),
              const SizedBox(width: 8),
              const Expanded(
                child: Text(
                  'MOOD LOG — THIS WEEK',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 1.2,
                  ),
                ),
              ),
              Text(
                '$loggedDays/${days.length} days',
                style: const TextStyle(
                  color: Color(0xB3FFFFFF),
                  fontSize: 12,
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (final day in days)
                Expanded(
                  child: _DayCell(
                    day: day,
                    isToday: MoodLogService.dayOf(day.date) == today,
                  ),
                ),
            ],
          ),
          if (loggedDays == 0) ...[
            const SizedBox(height: 12),
            const Text(
              'No moods logged yet this week — tap a mood above and '
              'it will appear here.',
              style: TextStyle(
                color: Color(0xE6FFFFFF),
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

class _DayCell extends StatelessWidget {
  const _DayCell({required this.day, required this.isToday});

  final MoodLogDay day;
  final bool isToday;

  @override
  Widget build(BuildContext context) {
    final mood = day.mood;
    final theme =
        mood != null ? MoodTheme.byMood[mood]! : null;
    final weekday = MoodLogCard._weekdayLabels[day.date.weekday - 1];

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          weekday,
          style: TextStyle(
            color: isToday
                ? Colors.white
                : const Color(0xB3FFFFFF),
            fontSize: 11,
            fontWeight: isToday ? FontWeight.w700 : FontWeight.w400,
          ),
        ),
        const SizedBox(height: 6),
        Container(
          width: 38,
          height: 38,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: theme != null
                ? theme.orbBase.withValues(alpha: 0.35)
                : Colors.transparent,
            border: Border.all(
              color: isToday
                  ? Colors.white
                  : const Color(0x59FFFFFF),
              width: isToday ? 2 : 1,
            ),
          ),
          child: mood != null
              ? Icon(mood.icon, color: Colors.white, size: 20)
              : null,
        ),
        const SizedBox(height: 6),
        Text(
          '${day.date.day}',
          style: const TextStyle(
            color: Color(0xB3FFFFFF),
            fontSize: 11,
          ),
        ),
      ],
    );
  }
}

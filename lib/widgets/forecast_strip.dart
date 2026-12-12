import 'package:material_ui/material_ui.dart';

import '../services/weather_service.dart';
import '../theme/mood_theme.dart';

/// 7-day forecast strip (v2 — mockup): a row of small white day
/// cells, each with the weather icon, weekday and date, as in the
/// approved liquid mockup. The strip is driven by the live Open-Meteo
/// daily forecast; when the forecast cannot be loaded the caller
/// hides the strip instead of faking days.
///
/// v3.1: [accent] is the active mood's accent colour — today's cell
/// is ringed in it.
///
/// v1.12.1: pass [theme] and the cells follow the scene (the old
/// hardcoded white 0.92 cells with #333/#777 text glared on the
/// dark scenes and the #777 temp failed contrast). Without a
/// theme the legacy light look is kept (standalone tests).
class ForecastStrip extends StatelessWidget {
  const ForecastStrip({
    super.key,
    required this.days,
    required this.accent,
    this.theme,
  });

  /// Exactly the forecast days to show (usually 7), oldest first.
  final List<ForecastDay> days;

  /// Active mood's accent colour (v3.1) — today ring.
  final Color accent;

  /// Active mood's theme (v1.12.1) — scene-aware cell colours.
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
    return Row(
      children: [
        for (final day in days)
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 3),
              child: _ForecastCell(day: day, accent: accent, theme: theme),
            ),
          ),
      ],
    );
  }
}

class _ForecastCell extends StatelessWidget {
  const _ForecastCell({required this.day, required this.accent, this.theme});

  final ForecastDay day;

  /// Active mood's accent colour (v3.1) — today ring.
  final Color accent;

  /// Active mood's theme (v1.12.1) — scene-aware cell colours.
  final MoodTheme? theme;

  @override
  Widget build(BuildContext context) {
    final String weekday = ForecastStrip._weekdayLabels[day.date.weekday - 1];
    final bool isToday =
        day.date.year == DateTime.now().year &&
        day.date.month == DateTime.now().month &&
        day.date.day == DateTime.now().day;

    final MoodTheme? theme = this.theme;
    final bool dark = theme?.isDarkScene ?? false;
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 2),
      decoration: BoxDecoration(
        // v1.12.1 — glass cell per scene, not solid white.
        color: theme == null
            ? Colors.white.withValues(alpha: 0.92)
            : Colors.white.withValues(alpha: dark ? 0.10 : 0.50),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: isToday
              ? (theme != null && !dark ? theme.filledAccent : accent)
              : (theme?.chipBorder ?? Colors.white.withValues(alpha: 0.6)),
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
          Icon(
            day.condition.icon,
            // v1.12.1 — accent cut that survives the scene.
            color: theme == null
                ? const Color(0xFF5B5BD6)
                : (dark ? theme.accent : theme.filledAccent),
            size: 20,
          ),
          const SizedBox(height: 5),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              weekday,
              maxLines: 1,
              softWrap: false,
              style: TextStyle(
                color: theme?.textPrimary ?? const Color(0xFF333333),
                fontSize: 11,
                fontWeight: FontWeight.w600,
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
              style: TextStyle(
                color: theme?.textPrimary ?? const Color(0xFF333333),
                fontSize: 12,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
          const SizedBox(height: 2),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              '${day.tempMaxC.round()}°',
              maxLines: 1,
              softWrap: false,
              style: TextStyle(
                // v1.12.1 — was #777 at 10px (failed contrast).
                color: theme?.textSecondary ?? const Color(0xFF777777),
                fontSize: 10,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

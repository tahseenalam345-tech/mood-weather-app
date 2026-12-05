import 'package:material_ui/material_ui.dart';

import '../services/weather_service.dart';

/// 7-day forecast strip (v2 — mockup): a row of small white day
/// cells, each with the weather icon, weekday and date, as in the
/// approved liquid mockup. The strip is driven by the live Open-Meteo
/// daily forecast; when the forecast cannot be loaded the caller
/// hides the strip instead of faking days.
///
/// v3.1: [accent] is the active mood's accent colour — today's cell
/// is ringed in it.
class ForecastStrip extends StatelessWidget {
  const ForecastStrip({super.key, required this.days, required this.accent});

  /// Exactly the forecast days to show (usually 7), oldest first.
  final List<ForecastDay> days;

  /// Active mood's accent colour (v3.1) — today ring.
  final Color accent;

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
              child: _ForecastCell(day: day, accent: accent),
            ),
          ),
      ],
    );
  }
}

class _ForecastCell extends StatelessWidget {
  const _ForecastCell({required this.day, required this.accent});

  final ForecastDay day;

  /// Active mood's accent colour (v3.1) — today ring.
  final Color accent;

  @override
  Widget build(BuildContext context) {
    final String weekday =
        ForecastStrip._weekdayLabels[day.date.weekday - 1];
    final bool isToday = day.date.year == DateTime.now().year &&
        day.date.month == DateTime.now().month &&
        day.date.day == DateTime.now().day;

    return Container(
      padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 2),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.92),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: isToday
              ? accent
              : Colors.white.withValues(alpha: 0.6),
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
          Icon(day.condition.icon,
              color: const Color(0xFF5B5BD6), size: 20),
          const SizedBox(height: 5),
          Text(
            weekday,
            style: const TextStyle(
              color: Color(0xFF333333),
              fontSize: 11,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            '${day.date.day}',
            style: const TextStyle(
              color: Color(0xFF333333),
              fontSize: 12,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            '${day.tempMaxC.round()}°',
            style: const TextStyle(
              color: Color(0xFF777777),
              fontSize: 10,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

import 'package:material_ui/material_ui.dart';

import '../models/mood.dart';
import '../services/weekly_report.dart';
import '../theme/mood_theme.dart';
import 'glass_card.dart';

/// Weekly mood report: each logged mood as a share of the week's
/// logged days, with its weather label and a percentage bar, plus a
/// friendly summary line. A week with no entries shows an honest
/// empty state — never zeros dressed up as data.
class WeeklyReportCard extends StatelessWidget {
  const WeeklyReportCard({
    super.key,
    required this.report,
    this.title = 'WEEKLY REPORT',
  });

  final WeeklyReport report;

  /// Header text — 'WEEKLY REPORT' on Home, 'LAST 30 DAYS' on the
  /// Report page's second card.
  final String title;

  @override
  Widget build(BuildContext context) {
    return GlassCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.bar_chart_outlined,
                  color: Colors.white, size: 20),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  title,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 1.2,
                  ),
                ),
              ),
              Text(
                '${report.loggedDays} of ${report.days.length} days logged',
                style: const TextStyle(
                  color: Color(0xB3FFFFFF),
                  fontSize: 12,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          if (report.isEmpty)
            const Text(
              'No moods logged this week yet. Pick a mood each day '
              'and your week will show up here — like 60% sunny, '
              '40% rainy.',
              style: TextStyle(
                color: Color(0xE6FFFFFF),
                fontSize: 14,
                height: 1.4,
              ),
            )
          else ...[
            Text(
              report.summary,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 15,
                fontWeight: FontWeight.w600,
                height: 1.4,
              ),
            ),
            const SizedBox(height: 12),
            for (final entry in report.ranked)
              _MoodShareRow(
                mood: entry.mood,
                count: entry.count,
                share: entry.share,
              ),
          ],
        ],
      ),
    );
  }
}

class _MoodShareRow extends StatelessWidget {
  const _MoodShareRow({
    required this.mood,
    required this.count,
    required this.share,
  });

  final Mood mood;
  final int count;
  final double share;

  @override
  Widget build(BuildContext context) {
    final theme = MoodTheme.byMood[mood]!;
    final pct = (share * 100).round();

    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        children: [
          Container(
            width: 30,
            height: 30,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: theme.orbBase.withValues(alpha: 0.35),
              border: Border.all(
                color: const Color(0x59FFFFFF),
              ),
            ),
            child: Icon(mood.icon, color: Colors.white, size: 16),
          ),
          const SizedBox(width: 10),
          SizedBox(
            width: 92,
            child: Text(
              '${mood.labelRoman} · ${mood.weather}',
              style: const TextStyle(
                color: Colors.white,
                fontSize: 13,
              ),
              overflow: TextOverflow.ellipsis,
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(5),
              child: Container(
                height: 10,
                color: Colors.white.withValues(alpha: 0.18),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: FractionallySizedBox(
                    widthFactor: share.clamp(0.0, 1.0),
                    child: Container(color: theme.orbBase),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(width: 8),
          SizedBox(
            width: 40,
            child: Text(
              '$pct%',
              textAlign: TextAlign.right,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 13,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

import 'package:material_ui/material_ui.dart';

import '../models/mood.dart';
import '../theme/mood_theme.dart';

const List<String> _monthNames = <String>[
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'May',
  'Jun',
  'Jul',
  'Aug',
  'Sep',
  'Oct',
  'Nov',
  'Dec',
];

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

/// The shareable report summary card (v1.1 Report analytics):
/// a fixed 360-wide image in the dominant mood's gradient — the
/// dominant mood orb, total entries, streak, average intensity,
/// the top 3 moods with shares, and one top insight line.
///
/// Rendered to PNG with the screenshot package (same pattern as
/// [shareMoodCard] in share_card.dart) and shared via share_plus.
/// Every number on it comes from the caller's computed analytics —
/// the card itself invents nothing.
class ReportSummaryCard extends StatelessWidget {
  const ReportSummaryCard({
    super.key,
    required this.dominantMood,
    required this.timeframeLabel,
    required this.totalEntries,
    required this.streak,
    required this.averageIntensity,
    required this.topMoods,
    required this.insightLine,
  });

  /// The most-logged mood in the selected range.
  final Mood dominantMood;

  /// e.g. "Last 7 days", "Last 30 days", "All time".
  final String timeframeLabel;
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

  @override
  Widget build(BuildContext context) {
    final MoodTheme theme = MoodTheme.byMood[dominantMood]!;
    final DateTime now = DateTime.now();
    final String date =
        '${now.day} ${_monthNames[now.month - 1]} ${now.year}';

    return Container(
      width: 360,
      height: 600,
      padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 30),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(32),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            theme.gradientTop,
            theme.gradientMiddle,
            theme.gradientBottom,
          ],
          stops: const [0.0, 0.55, 1.0],
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          const Text(
            'MOOD WEATHER',
            style: TextStyle(
              color: Color(0xB32D2638),
              fontSize: 12,
              fontWeight: FontWeight.w600,
              letterSpacing: 3.0,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            timeframeLabel.toUpperCase(),
            style: const TextStyle(
              color: Color(0xB32D2638),
              fontSize: 11,
              fontWeight: FontWeight.w600,
              letterSpacing: 2.0,
            ),
          ),
          const SizedBox(height: 22),
          // Dominant mood orb.
          Container(
            width: 104,
            height: 104,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: RadialGradient(
                colors: [theme.orbGlow, theme.orbBase],
                stops: const [0.25, 1.0],
              ),
              border: Border.all(color: Colors.white.withValues(alpha: 0.6)),
              boxShadow: [
                BoxShadow(
                  color: theme.orbGlow.withValues(alpha: 0.5),
                  blurRadius: 28,
                  offset: const Offset(0, 8),
                ),
              ],
            ),
            child: Icon(dominantMood.icon, color: Colors.white, size: 50),
          ),
          const SizedBox(height: 16),
          Text(
            dominantMood.labelRoman,
            style: const TextStyle(
              color: MoodTheme.ink,
              fontSize: 32,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            '${dominantMood.labelEnglish} · ${dominantMood.feeling}',
            style: const TextStyle(
              color: Color(0xD92D2638),
              fontSize: 14,
            ),
          ),
          const SizedBox(height: 20),
          // Stat row: entries / streak / avg intensity.
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              _Stat(
                value: '$totalEntries',
                label: totalEntries == 1 ? 'entry' : 'entries',
              ),
              const SizedBox(width: 26),
              _Stat(
                value: '$streak',
                label: streak == 1 ? 'day streak' : 'day streak',
              ),
              const SizedBox(width: 26),
              _Stat(
                value: averageIntensity == null
                    ? '—'
                    : averageIntensity!.toStringAsFixed(1),
                label: 'avg intensity',
              ),
            ],
          ),
          const SizedBox(height: 22),
          // Top moods with share bars.
          ...topMoods.map((ReportTopMood top) {
            final MoodTheme moodTheme = MoodTheme.byMood[top.mood]!;
            final String pct =
                (top.share * 100).toStringAsFixed(top.share * 100 % 1 == 0
                    ? 0
                    : 1);
            return Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        top.mood.labelRoman,
                        style: const TextStyle(
                          color: MoodTheme.ink,
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      Text(
                        '$pct% · ${top.count}',
                        style: const TextStyle(
                          color: Color(0xD92D2638),
                          fontSize: 13,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 5),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(4),
                    child: LinearProgressIndicator(
                      value: top.share.clamp(0.0, 1.0),
                      minHeight: 7,
                      backgroundColor: Colors.white.withValues(alpha: 0.35),
                      valueColor: AlwaysStoppedAnimation<Color>(
                        moodTheme.accent,
                      ),
                    ),
                  ),
                ],
              ),
            );
          }),
          const SizedBox(height: 8),
          Text(
            insightLine,
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: MoodTheme.ink,
              fontSize: 14,
              fontStyle: FontStyle.italic,
              height: 1.45,
            ),
          ),
          const Spacer(),
          Text(
            date,
            style: const TextStyle(
              color: Color(0xB32D2638),
              fontSize: 13,
            ),
          ),
          const SizedBox(height: 4),
          const Text(
            'Made with Mood Weather',
            style: TextStyle(
              color: Color(0xB32D2638),
              fontSize: 12,
            ),
          ),
        ],
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat({required this.value, required this.label});

  final String value;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Text(
          value,
          style: const TextStyle(
            color: MoodTheme.ink,
            fontSize: 22,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          label,
          style: const TextStyle(
            color: Color(0xB32D2638),
            fontSize: 11,
          ),
        ),
      ],
    );
  }
}

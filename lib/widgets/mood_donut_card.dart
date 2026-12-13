import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../models/mood.dart';
import '../services/mood_log_service.dart';
import '../theme/app_fonts.dart';
import '../theme/mood_theme.dart';
import 'glass_card.dart';

/// Basic version (v1.17.0) — the whole "report": one circle graph
/// of mood distribution, shown on the merged Log & Report page.
/// Adapted from the full Report page's donut (the original is
/// preserved in extra/lib/screens/report_screen.dart).
class MoodDonutCard extends StatelessWidget {
  const MoodDonutCard({
    super.key,
    required this.entries,
    required this.accent,
    this.theme,
  });

  final List<MoodLogEntry> entries;
  final Color accent;
  final MoodTheme? theme;

  @override
  Widget build(BuildContext context) {
    final Color ink = theme?.textPrimary ?? MoodTheme.ink;
    final Color inkSoft = theme?.textSecondary ?? MoodTheme.inkSoft;
    final Map<Mood, int> counts = <Mood, int>{
      for (final Mood mood in Mood.values) mood: 0,
    };
    for (final MoodLogEntry entry in entries) {
      counts[entry.mood] = counts[entry.mood]! + 1;
    }
    final int total = entries.length;
    final List<Mood> present = Mood.values
        .where((Mood mood) => counts[mood]! > 0)
        .toList();

    return GlassCard(
      frosted: false,
      accent: accent,
      theme: theme,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'MOOD REPORT',
            textAlign: TextAlign.center,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppFonts.jakarta(
              color: inkSoft,
              fontSize: 12,
              fontWeight: FontWeight.w700,
              letterSpacing: 1.5,
            ),
          ),
          const SizedBox(height: 16),
          if (total == 0)
            Text(
              'Log a mood and your circle graph will appear here.',
              textAlign: TextAlign.center,
              style: AppFonts.jakarta(color: inkSoft, fontSize: 14),
            )
          else ...[
            Center(
              child: SizedBox(
                width: 200,
                height: 200,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    TweenAnimationBuilder<double>(
                      tween: Tween<double>(begin: 0, end: 1),
                      duration: const Duration(milliseconds: 700),
                      curve: Curves.easeOutCubic,
                      builder: (context, progress, _) {
                        return CustomPaint(
                          size: const Size(200, 200),
                          painter: _DonutPainter(
                            counts: counts,
                            total: total,
                            progress: progress,
                            lightScene: !(theme?.isDarkScene ?? false),
                          ),
                        );
                      },
                    ),
                    Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          '$total',
                          style: AppFonts.jakarta(
                            color: ink,
                            fontSize: 30,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        Text(
                          total == 1 ? 'entry' : 'entries',
                          style: AppFonts.jakarta(
                            color: inkSoft,
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),
            for (final Mood mood in present)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 3),
                child: Row(
                  children: [
                    Container(
                      width: 12,
                      height: 12,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: (theme?.isDarkScene ?? false)
                            ? MoodTheme.byMood[mood]!.accent
                            : MoodTheme.byMood[mood]!.filledAccent,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        mood.labelRoman,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppFonts.jakarta(
                          color: ink,
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    Text(
                      '${counts[mood]} · '
                      '${(counts[mood]! * 100 / total).round()}%',
                      style: AppFonts.jakarta(
                        color: inkSoft,
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ],
      ),
    );
  }
}

/// One arc per mood with a count, coloured by the mood's theme
/// accent; the sweep grows with [progress].
class _DonutPainter extends CustomPainter {
  _DonutPainter({
    required this.counts,
    required this.total,
    required this.progress,
    required this.lightScene,
  });

  final Map<Mood, int> counts;
  final int total;
  final double progress;
  final bool lightScene;

  final Paint _paint = Paint()
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.butt;

  @override
  void paint(Canvas canvas, Size size) {
    if (total == 0) return;
    final Offset center = Offset(size.width / 2, size.height / 2);
    final double scale = size.width / 220;
    final double radius = 78 * scale;
    const double gap = 0.03;
    double start = -math.pi / 2;
    for (final Mood mood in Mood.values) {
      final int count = counts[mood]!;
      if (count == 0) continue;
      final double sweep = (count / total) * math.pi * 2;
      final MoodTheme arcTheme = MoodTheme.byMood[mood]!;
      _paint
        ..color = lightScene ? arcTheme.filledAccent : arcTheme.accent
        ..strokeWidth = 26 * scale;
      canvas.drawArc(
        Rect.fromCircle(center: center, radius: radius),
        start + gap / 2,
        math.max(0.0, sweep - gap) * progress.clamp(0.0, 1.0),
        false,
        _paint,
      );
      start += sweep;
    }
  }

  @override
  bool shouldRepaint(covariant _DonutPainter old) =>
      old.counts != counts ||
      old.total != total ||
      old.progress != progress ||
      old.lightScene != lightScene;
}

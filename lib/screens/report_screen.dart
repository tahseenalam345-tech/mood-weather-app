import 'package:material_ui/material_ui.dart';

import '../services/mood_log_service.dart';
import '../services/weekly_report.dart';
import '../theme/app_fonts.dart';
import '../theme/mood_theme.dart';
import '../widgets/placeholder_card.dart';
import '../widgets/weekly_report_card.dart';

/// Weekly report page (v2) — the full report.
///
/// The 7-day report on top, then the same breakdown for the last
/// 30 days, so longer patterns show up too. Empty weeks show the
/// honest empty state — never zeros dressed up as data.
class ReportScreen extends StatelessWidget {
  const ReportScreen({
    super.key,
    required this.logService,
    required this.logDays,
    required this.logUnavailable,
    required this.accent,
    this.theme,
  });

  final MoodLogService? logService;
  final List<MoodLogDay>? logDays;
  final bool logUnavailable;

  /// Active mood's accent colour (v3.1) — card borders, bar tint.
  final Color accent;

  /// Active mood's theme (v4) — drives the adaptive text + glass.
  /// Without it the text stays the v3 dark ink.
  final MoodTheme? theme;

  @override
  Widget build(BuildContext context) {
    final List<MoodLogDay>? last30 = logService?.lastDays(30);
    final Color ink = theme?.textPrimary ?? MoodTheme.ink;
    final Color inkSoft = theme?.textSecondary ?? MoodTheme.inkSoft;

    return SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Weekly Report',
              textAlign: TextAlign.center,
              style: AppFonts.jakarta(
                color: ink,
                fontSize: 20,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              'How your week felt — as shares of the days you logged.',
              textAlign: TextAlign.center,
              style: AppFonts.jakarta(
                color: inkSoft,
                fontSize: 13,
              ),
            ),
            const SizedBox(height: 18),
            _weekCard(),
            const SizedBox(height: 16),
            if (last30 != null)
              WeeklyReportCard(
                report: WeeklyReport(last30),
                title: 'LAST 30 DAYS',
                accent: accent,
                theme: theme,
              ),
            const SizedBox(height: 24),
          ],
        ),
      ),
    );
  }

  Widget _weekCard() {
    if (logDays != null) {
      return WeeklyReportCard(
        report: WeeklyReport(logDays!),
        accent: accent,
        theme: theme,
      );
    }
    if (logUnavailable) {
      return PlaceholderCard(
        icon: Icons.bar_chart_outlined,
        title: 'WEEKLY REPORT',
        message:
            'The weekly report needs the mood log, which could not be '
            'opened on this device.',
        theme: theme,
      );
    }
    return PlaceholderCard(
      icon: Icons.bar_chart_outlined,
      title: 'WEEKLY REPORT',
      message: 'Opening your mood log…',
      theme: theme,
    );
  }
}

import 'package:material_ui/material_ui.dart';

import '../models/mood.dart';
import '../services/mood_log_service.dart';
import '../theme/app_fonts.dart';
import '../theme/mood_theme.dart';
import '../widgets/glass_card.dart';
import '../widgets/mood_log_card.dart';
import '../widgets/placeholder_card.dart';

/// Mood Log page (v2) — the full daily log.
///
/// The last-7-days card on top, then every logged day (newest
/// first): date, mood orb and weather label. Days with no entry are
/// simply not listed — nothing is faked.
class LogScreen extends StatelessWidget {
  const LogScreen({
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

  /// Active mood's accent colour (v3.1) — card borders, today ring.
  final Color accent;

  /// Active mood's theme (v4) — drives the adaptive text + glass.
  /// Without it the text stays the v3 dark ink.
  final MoodTheme? theme;

  @override
  Widget build(BuildContext context) {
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
              'Your Mood Log',
              textAlign: TextAlign.center,
              style: AppFonts.jakarta(
                color: ink,
                fontSize: 20,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              'One mood per day — tap a mood on Home and it lands here.',
              textAlign: TextAlign.center,
              style: AppFonts.jakarta(
                color: inkSoft,
                fontSize: 13,
              ),
            ),
            const SizedBox(height: 18),
            _weekCard(),
            const SizedBox(height: 16),
            _allEntriesCard(),
            const SizedBox(height: 24),
          ],
        ),
      ),
    );
  }

  Widget _weekCard() {
    if (logDays != null) {
      return MoodLogCard(days: logDays!, accent: accent, theme: theme);
    }
    if (logUnavailable) {
      return PlaceholderCard(
        icon: Icons.calendar_month_outlined,
        title: 'MOOD LOG — THIS WEEK',
        message:
            'The mood log could not be opened on this device, so days '
            'cannot be saved yet.',
        theme: theme,
      );
    }
    return PlaceholderCard(
      icon: Icons.calendar_month_outlined,
      title: 'MOOD LOG — THIS WEEK',
      message: 'Opening your mood log…',
      theme: theme,
    );
  }

  Widget _allEntriesCard() {
    final List<MoodLogDay> entries = logService?.allEntries() ?? <MoodLogDay>[];
    if (logService == null || logUnavailable) {
      return PlaceholderCard(
        icon: Icons.history_outlined,
        title: 'ALL ENTRIES',
        message: 'The mood log could not be opened on this device.',
        theme: theme,
      );
    }
    if (entries.isEmpty) {
      return PlaceholderCard(
        icon: Icons.history_outlined,
        title: 'ALL ENTRIES',
        message:
            'No moods logged yet. Pick a mood on Home each day and '
            'your history will build up here.',
        theme: theme,
      );
    }
    final Color ink = theme?.textPrimary ?? MoodTheme.ink;
    return GlassCard(
      accent: accent,
      theme: theme,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'ALL ENTRIES',
            style: TextStyle(
              color: ink,
              fontSize: 13,
              fontWeight: FontWeight.w700,
              letterSpacing: 1.2,
            ),
          ),
          const SizedBox(height: 12),
          for (final entry in entries)
            _EntryRow(entry: entry, theme: theme),
        ],
      ),
    );
  }
}

class _EntryRow extends StatelessWidget {
  const _EntryRow({required this.entry, this.theme});

  final MoodLogDay entry;

  /// Active mood's theme (v4) — drives the adaptive text.
  final MoodTheme? theme;

  static const List<String> _months = [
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

  @override
  Widget build(BuildContext context) {
    final Mood mood = entry.mood!;
    final MoodTheme theme = MoodTheme.byMood[mood]!;
    final String date =
        '${entry.date.day} ${_months[entry.date.month - 1]} ${entry.date.year}';
    final Color ink = this.theme?.textPrimary ?? MoodTheme.ink;
    final Color inkSoft = this.theme?.textSecondary ?? MoodTheme.inkSoft;

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: theme.orbBase.withValues(alpha: 0.4),
              border: Border.all(
                color: const Color(0x59FFFFFF),
              ),
            ),
            child: Icon(mood.icon, color: Colors.white, size: 20),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  mood.labelRoman,
                  style: AppFonts.jakarta(
                    color: ink,
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                Text(
                  mood.weather,
                  style: AppFonts.jakarta(
                    color: inkSoft,
                    fontSize: 12,
                  ),
                ),
              ],
            ),
          ),
          Text(
            date,
            style: AppFonts.jakarta(
              color: inkSoft,
              fontSize: 13,
            ),
          ),
        ],
      ),
    );
  }
}

import 'package:material_ui/material_ui.dart';

import '../theme/app_fonts.dart';
import '../theme/mood_theme.dart';
import 'glass_card.dart';

/// Honest empty-state card for features that arrive in a later phase.
/// Never shows fake data — only what the section will become.
///
/// v4: pass [theme] (the active mood's [MoodTheme]) and the text
/// adapts to the background — white on the dark scenes, dark
/// charcoal ink on the light ones. Without a theme the text stays
/// the v3 dark ink (used by standalone tests).
class PlaceholderCard extends StatelessWidget {
  const PlaceholderCard({
    super.key,
    required this.icon,
    required this.title,
    required this.message,
    this.theme,
  });

  final IconData icon;
  final String title;
  final String message;

  /// Active mood's theme (v4) — drives the adaptive text + glass.
  final MoodTheme? theme;

  @override
  Widget build(BuildContext context) {
    final Color ink = theme?.textPrimary ?? MoodTheme.ink;
    final Color inkSoft = theme?.textSecondary ?? MoodTheme.inkSoft;
    return GlassCard(
      frosted: false,
      theme: theme,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, color: ink, size: 20),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: AppFonts.jakarta(
                    color: ink,
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 1.2,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            message,
            style: AppFonts.jakarta(color: inkSoft, fontSize: 14, height: 1.4),
          ),
        ],
      ),
    );
  }
}

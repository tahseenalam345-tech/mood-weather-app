import 'package:material_ui/material_ui.dart';

import '../theme/app_fonts.dart';
import '../theme/mood_theme.dart';
import 'glass_card.dart';

/// Honest empty-state card for features that arrive in a later phase.
/// Never shows fake data — only what the section will become.
class PlaceholderCard extends StatelessWidget {
  const PlaceholderCard({
    super.key,
    required this.icon,
    required this.title,
    required this.message,
  });

  final IconData icon;
  final String title;
  final String message;

  @override
  Widget build(BuildContext context) {
    return GlassCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, color: MoodTheme.ink, size: 20),
              const SizedBox(width: 8),
              Text(
                title,
                style: AppFonts.jakarta(
                  color: MoodTheme.ink,
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 1.2,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            message,
            style: AppFonts.jakarta(
              color: MoodTheme.inkSoft,
              fontSize: 14,
              height: 1.4,
            ),
          ),
        ],
      ),
    );
  }
}

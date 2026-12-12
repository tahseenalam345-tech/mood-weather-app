import 'package:material_ui/material_ui.dart';

import '../theme/app_fonts.dart';
import '../theme/mood_theme.dart';
import 'scroll_activity.dart';

/// One section of an info sheet: an icon, a heading and the body
/// text that explains one real behaviour of the screen.
class InfoSheetSection {
  const InfoSheetSection({
    required this.icon,
    required this.heading,
    required this.body,
  });

  final IconData icon;
  final String heading;
  final String body;
}

/// Frosted-glass (i) button for screen headers — a translucent
/// circle with a white rim, matching the filter-chip glass on the
/// Log page. Tapping it opens the screen's info sheet.
class InfoButton extends StatelessWidget {
  const InfoButton({
    super.key,
    required this.onPressed,
    required this.ink,
    this.theme,
  });

  final VoidCallback onPressed;
  final Color ink;

  /// Active mood's theme (v1.12.1) — chip glass fill/border.
  final MoodTheme? theme;

  @override
  Widget build(BuildContext context) {
    // v1.12.1 — theme chip glass boosted +0.30 (hardcoded white
    // 0.35 washed out on dark scenes / bright artwork).
    final Color chipBase =
        theme?.chipFill ?? Colors.white.withValues(alpha: 0.35);
    final double boosted = chipBase.a + 0.30;
    return Container(
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: chipBase.withValues(alpha: boosted > 0.92 ? 0.92 : boosted),
        border: Border.all(
          color: theme?.chipBorder ?? Colors.white.withValues(alpha: 0.6),
        ),
      ),
      child: IconButton(
        onPressed: onPressed,
        tooltip: 'How this works',
        iconSize: 20,
        padding: EdgeInsets.zero,
        constraints: const BoxConstraints.tightFor(width: 40, height: 40),
        icon: Icon(Icons.info_outline, color: ink),
      ),
    );
  }
}

/// Frosted-glass "how this works" bottom sheet (Log + Report info
/// buttons). Same glass language as [GlassCard] — blur + gradient
/// fill, no Divider lines — with a drag handle, a title row with a
/// close button, and one icon-headed section per behaviour.
Future<void> showInfoSheet({
  required BuildContext context,
  required String title,
  required String subtitle,
  required List<InfoSheetSection> sections,
  MoodTheme? theme,
  Color? accent,
}) {
  final Color ink = theme?.textPrimary ?? MoodTheme.ink;
  final Color inkSoft = theme?.textSecondary ?? MoodTheme.inkSoft;
  final Color sheetAccent = accent ?? theme?.accent ?? MoodTheme.ink;
  // v1.12.1 — section icons use the deepened filledAccent on a
  // light scene (raw accent on its own 0.15 tint was ~2:1).
  final Color iconAccent = (theme != null && !theme.isDarkScene)
      ? theme.filledAccent
      : sheetAccent;
  // v1.12.1 — near-opaque sheetFill instead of the cardFill
  // gradient (which faded to 35% of itself over bright artwork).
  final Color sheetColor = theme?.sheetFill ?? const Color(0xF5FFFFFF);

  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    builder: (sheetContext) {
      final Size screenSize = MediaQuery.sizeOf(sheetContext);
      final double keyboardInset = MediaQuery.viewInsetsOf(sheetContext).bottom;
      final double usableHeight = (screenSize.height - keyboardInset).clamp(
        0.0,
        screenSize.height,
      );
      final double maxHeight = usableHeight * 0.92 < screenSize.height * 0.85
          ? usableHeight * 0.92
          : screenSize.height * 0.85;
      return Padding(
        padding: EdgeInsets.only(bottom: keyboardInset),
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: maxHeight),
          child: ClipRRect(
            borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
            // v1.13.0 faux glass: sheetFill is near-opaque, so
            // the old backdrop blur added cost, not readability.
            child: Container(
              decoration: BoxDecoration(
                borderRadius: const BorderRadius.vertical(
                  top: Radius.circular(28),
                ),
                color: sheetColor,
                border: Border.all(color: Colors.white.withValues(alpha: 0.35)),
              ),
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
              child: SafeArea(
                top: false,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Center(
                      child: Container(
                        width: 40,
                        height: 4,
                        decoration: BoxDecoration(
                          color: inkSoft.withValues(alpha: 0.35),
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    Row(
                      children: [
                        const SizedBox(width: 40),
                        Expanded(
                          child: Text(
                            title,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            textAlign: TextAlign.center,
                            style: AppFonts.jakarta(
                              color: ink,
                              fontSize: 19,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        IconButton(
                          onPressed: () => Navigator.of(sheetContext).pop(),
                          tooltip: 'Close',
                          iconSize: 22,
                          padding: EdgeInsets.zero,
                          constraints: const BoxConstraints.tightFor(
                            width: 40,
                            height: 40,
                          ),
                          icon: Icon(Icons.close, color: ink),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      subtitle,
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.center,
                      style: AppFonts.jakarta(
                        color: inkSoft,
                        fontSize: 13,
                        height: 1.4,
                      ),
                    ),
                    const SizedBox(height: 20),
                    Flexible(
                      child: SingleChildScrollView(
                        physics: kLightScrollPhysics,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            for (int i = 0; i < sections.length; i++) ...[
                              if (i > 0) const SizedBox(height: 20),
                              _InfoSectionRow(
                                section: sections[i],
                                ink: ink,
                                inkSoft: inkSoft,
                                accent: iconAccent,
                              ),
                            ],
                            const SizedBox(height: 8),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
    },
  );
}

class _InfoSectionRow extends StatelessWidget {
  const _InfoSectionRow({
    required this.section,
    required this.ink,
    required this.inkSoft,
    required this.accent,
  });

  final InfoSheetSection section;
  final Color ink;
  final Color inkSoft;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 40,
          height: 40,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: accent.withValues(alpha: 0.20),
          ),
          child: Icon(section.icon, color: accent, size: 20),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                section.heading,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: AppFonts.jakarta(
                  color: ink,
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                section.body,
                style: AppFonts.jakarta(
                  color: inkSoft,
                  fontSize: 13.5,
                  height: 1.5,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

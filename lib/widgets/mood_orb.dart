import 'package:material_ui/material_ui.dart';

import '../models/mood.dart';
import '../theme/mood_theme.dart';

/// Glossy liquid orb for one mood. Each orb keeps its own mood colours
/// (as in the mockups); the selected orb glows and grows slightly.
/// Tapping it switches the whole screen theme.
class MoodOrb extends StatelessWidget {
  const MoodOrb({
    super.key,
    required this.mood,
    required this.screenTheme,
    required this.selected,
    required this.onTap,
  });

  final Mood mood;
  final MoodTheme screenTheme;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final MoodTheme orbTheme = MoodTheme.byMood[mood]!;

    return GestureDetector(
      onTap: onTap,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          AnimatedScale(
            scale: selected ? 1.1 : 1.0,
            duration: const Duration(milliseconds: 250),
            curve: Curves.easeOutBack,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 300),
              width: 76,
              height: 76,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: RadialGradient(
                  center: const Alignment(-0.35, -0.4),
                  radius: 0.9,
                  colors: [
                    Colors.white.withValues(alpha: 0.85),
                    orbTheme.orbBase.withValues(alpha: 0.85),
                    orbTheme.orbBase,
                  ],
                  stops: const [0.0, 0.25, 1.0],
                ),
                border: Border.all(
                  color: Colors.white.withValues(alpha: 0.55),
                  width: 1.5,
                ),
                boxShadow: [
                  if (selected)
                    BoxShadow(
                      color: orbTheme.orbGlow.withValues(alpha: 0.9),
                      blurRadius: 26,
                      spreadRadius: 2,
                    )
                  else
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.18),
                      blurRadius: 12,
                      offset: const Offset(0, 4),
                    ),
                ],
              ),
              child: Stack(
                children: [
                  // Glassy highlight, top left.
                  Positioned(
                    top: 10,
                    left: 14,
                    child: Container(
                      width: 26,
                      height: 14,
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.65),
                        borderRadius: BorderRadius.circular(7),
                      ),
                    ),
                  ),
                  Center(
                    child: Icon(mood.icon, color: Colors.white, size: 30),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            mood.labelRoman,
            style: TextStyle(
              color: screenTheme.textPrimary,
              fontSize: 13,
              fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }
}

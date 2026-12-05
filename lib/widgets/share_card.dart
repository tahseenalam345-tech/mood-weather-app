import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';
import 'package:screenshot/screenshot.dart';
import 'package:share_plus/share_plus.dart';

import '../models/mood.dart';
import '../services/weather_service.dart';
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

/// The shareable mood card (Phase 4): a fixed 360x560 image in the
/// liquid design — gradient, glossy mood orb, quote, and the live
/// weather line.
///
/// The weather line appears ONLY when [snapshot] is a real live
/// snapshot ([WeatherSnapshot.isLive]); a placeholder or missing
/// snapshot shows no weather line at all, so the card never presents
/// fake live data as real.
///
/// v3.1: the card uses the mood's light mesh gradient with dark ink
/// text (same as the app screen) — the mood's accent tints the
/// weather pill's border.
class ShareCard extends StatelessWidget {
  const ShareCard({
    super.key,
    required this.mood,
    required this.theme,
    required this.quote,
    this.snapshot,
  });

  final Mood mood;
  final MoodTheme theme;
  final String quote;
  final WeatherSnapshot? snapshot;

  @override
  Widget build(BuildContext context) {
    final DateTime now = DateTime.now();
    final String date =
        '${now.day} ${_monthNames[now.month - 1]} ${now.year}';
    final WeatherSnapshot? live =
        (snapshot != null && snapshot!.isLive) ? snapshot : null;

    return Container(
      width: 360,
      height: 560,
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
          const SizedBox(height: 26),
          // Glossy mood orb.
          Container(
            width: 128,
            height: 128,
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
            child: Icon(mood.icon, color: Colors.white, size: 62),
          ),
          const SizedBox(height: 22),
          Text(
            mood.labelRoman,
            style: const TextStyle(
              color: MoodTheme.ink,
              fontSize: 34,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            '${mood.labelEnglish} · ${mood.weather}',
            style: const TextStyle(
              color: Color(0xD92D2638),
              fontSize: 15,
            ),
          ),
          const SizedBox(height: 18),
          // Live weather line — only for real live data.
          if (live != null)
            Container(
              padding:
                  const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
              decoration: BoxDecoration(
                color: const Color(0x59FFFFFF),
                borderRadius: BorderRadius.circular(20),
                border: Border.all(
                  color: theme.accent.withValues(alpha: 0.5),
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(live.condition.icon, color: MoodTheme.ink, size: 18),
                  const SizedBox(width: 8),
                  Flexible(
                    child: Text(
                      '${live.display} · ${live.condition.label}',
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: MoodTheme.ink,
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          const SizedBox(height: 22),
          Text(
            '"$quote"',
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: MoodTheme.ink,
              fontSize: 18,
              fontStyle: FontStyle.italic,
              height: 1.5,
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

/// Renders [card] to a PNG and opens the platform share sheet.
///
/// Throws on capture or share failure — the caller shows an honest
/// error instead of pretending the card was shared.
Future<void> shareMoodCard({
  required ShareCard card,
  required BuildContext context,
  String? shareText,
}) async {
  final ScreenshotController controller = ScreenshotController();
  final Uint8List png = await controller.captureFromWidget(
    card,
    context: context,
    pixelRatio: 2.0,
  );
  final String fileName = 'mood-weather-${card.mood.id}.png';
  await Share.shareXFiles(
    <XFile>[
      XFile.fromData(
        png,
        name: fileName,
        mimeType: 'image/png',
      ),
    ],
    text: shareText,
    subject: 'Mood Weather',
    // XFile.fromData ignores `name` on non-web platforms, so the
    // file would otherwise be shared without a name.
    fileNameOverrides: <String>[fileName],
  );
}

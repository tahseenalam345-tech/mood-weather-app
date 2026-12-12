import 'package:material_ui/material_ui.dart';

import '../services/user_profile_service.dart';
import '../services/weather_service.dart';
import '../theme/app_fonts.dart';
import '../theme/mood_theme.dart';
import 'weather_condition_icon.dart';

/// Live-weather chip (v3 — frosted glass pill).
///
/// The pill from the reference image: translucent glass
/// (sigma 15), a frosted fill, a 1.2px white gradient border, and
/// the condition icon + temperature/city. Shows a small LIVE badge
/// only when the data really came from the Open-Meteo API
/// ([WeatherSnapshot.isLive]). Placeholder snapshots show no badge.
///
/// v4: pass [theme] (the active mood's [MoodTheme]) and the pill
/// adapts to the background — light scenes keep the white 0.25
/// fill with dark charcoal ink; dark scenes switch to a black
/// 0.25 fill with crisp white text, so the chip stays readable
/// over the live rain, fire, stars and fog. Without a theme the
/// pill keeps the v3 light look (used by standalone tests).
class WeatherChip extends StatelessWidget {
  const WeatherChip({
    super.key,
    required this.snapshot,
    this.theme,
    this.temperatureUnit = TemperatureUnit.celsius,
  });

  final WeatherSnapshot snapshot;

  /// Active mood's theme (v4) — drives the adaptive pill.
  final MoodTheme? theme;

  /// Temperature unit (v1.0.0 — Settings). The stored snapshot is
  /// always Celsius; the pill converts at display time only.
  final TemperatureUnit temperatureUnit;

  @override
  Widget build(BuildContext context) {
    final Color ink = theme?.textPrimary ?? MoodTheme.ink;
    final String display =
        '${temperatureUnit.format(snapshot.temperatureC)} ${snapshot.city}';
    return _FrostedPill(
      theme: theme,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          WeatherConditionIcon(
            condition: snapshot.condition,
            isDay: snapshot.isDay,
            size: 20,
            color: ink,
          ),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              display,
              maxLines: 1,
              softWrap: false,
              overflow: TextOverflow.ellipsis,
              style: AppFonts.jakarta(
                color: ink,
                fontSize: 15,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          if (snapshot.isLive) ...[
            const SizedBox(width: 8),
            _LiveBadge(theme: theme),
          ],
        ],
      ),
    );
  }
}

/// Small green "live" marker — only rendered for real API data.
class _LiveBadge extends StatelessWidget {
  const _LiveBadge({this.theme});

  final MoodTheme? theme;

  @override
  Widget build(BuildContext context) {
    // v1.12.1 — scene-aware green: the old #22A35C failed on
    // light glass; dark scenes keep a brighter cut.
    final Color green = (theme?.isDarkScene ?? false)
        ? const Color(0xFF2FBF71)
        : const Color(0xFF147A43);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 7,
          height: 7,
          decoration: BoxDecoration(color: green, shape: BoxShape.circle),
        ),
        const SizedBox(width: 4),
        Text(
          'LIVE',
          maxLines: 1,
          softWrap: false,
          style: AppFonts.jakarta(
            color: green,
            fontSize: 11,
            fontWeight: FontWeight.w800,
            letterSpacing: 0.5,
          ),
        ),
      ],
    );
  }
}

/// Honest error state for the chip: no temperature is invented, and
/// tapping retries the live fetch.
class WeatherUnavailableChip extends StatelessWidget {
  const WeatherUnavailableChip({super.key, required this.onRetry, this.theme});

  final VoidCallback onRetry;

  /// Active mood's theme (v4) — drives the adaptive pill.
  final MoodTheme? theme;

  @override
  Widget build(BuildContext context) {
    final Color ink = theme?.textPrimary ?? MoodTheme.ink;
    return GestureDetector(
      onTap: onRetry,
      child: _FrostedPill(
        theme: theme,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.cloud_off_outlined, color: ink, size: 18),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                'Live weather unavailable — tap to retry',
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: AppFonts.jakarta(
                  color: ink,
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Loading state for the chip: an hourglass and "Loading weather…".
/// Never shows a made-up temperature or city while the live fetch
/// is still running. (Deliberately a static icon, not a spinning
/// progress indicator: a repeating animation in this chip hung the
/// widget test suite when run after the full-app tests.)
class WeatherLoadingChip extends StatelessWidget {
  const WeatherLoadingChip({super.key, this.theme});

  /// Active mood's theme (v4) — drives the adaptive pill.
  final MoodTheme? theme;

  @override
  Widget build(BuildContext context) {
    final Color ink = theme?.textPrimary ?? MoodTheme.ink;
    return _FrostedPill(
      theme: theme,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.hourglass_empty, color: ink, size: 16),
          const SizedBox(width: 8),
          Flexible(
            child: Text(
              'Loading weather…',
              maxLines: 1,
              softWrap: false,
              overflow: TextOverflow.ellipsis,
              style: AppFonts.jakarta(
                color: ink,
                fontSize: 13,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// The frosted glass pill shared by the three chip states: a
/// translucent fill (flat since v1.9.1 — no BackdropFilter on
/// this small pill; fill alpha boosted so it reads the same),
/// 1.2px white gradient border. The
/// fill follows the mood theme — white 0.28 on light scenes,
/// black 0.25 on dark scenes (v4). v4.4: the pill has its own
/// glass ([MoodTheme.chipFill] / [MoodTheme.chipBorder]) — on
/// Thaka Hua it is dark-obsidian (black 0.35 + 1px crisp white
/// 0.22 specular border) so the deep space background shines
/// through cleanly.
class _FrostedPill extends StatelessWidget {
  const _FrostedPill({required this.child, this.theme});

  final Widget child;

  /// Active mood's theme (v4) — drives the adaptive fill.
  final MoodTheme? theme;

  @override
  Widget build(BuildContext context) {
    final MoodTheme? theme = this.theme;
    final Color baseFill = theme == null
        ? Colors.white.withValues(alpha: 0.25)
        : theme.chipFill;
    // v1.9.1: no backdrop blur on this small pill — boost the
    // fill alpha so contrast over the live scene is unchanged.
    final Color fill = baseFill.withValues(
      alpha: (baseFill.a + 0.16).clamp(0.0, 0.88),
    );
    final Color borderTop = theme == null
        ? Colors.white.withValues(alpha: 0.75)
        : theme.chipBorder;
    final Color borderBottom = theme == null
        ? Colors.white.withValues(alpha: 0.15)
        : theme.chipBorder.withValues(alpha: theme.chipBorder.a * 0.35);
    // v1.14.0: cap the pill so a long city / retry label can
    // never push past the hero stage on a 320 px phone; the
    // Flexible text inside ellipsizes/wraps within the cap.
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 252),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(20),
        child: Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(20),
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [borderTop, borderBottom],
            ),
          ),
          child: Container(
            margin: const EdgeInsets.all(1.2),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(18),
              color: fill,
            ),
            child: child,
          ),
        ),
      ),
    );
  }
}

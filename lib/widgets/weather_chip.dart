import 'dart:ui';

import 'package:material_ui/material_ui.dart';

import '../services/weather_service.dart';
import '../theme/app_fonts.dart';
import '../theme/mood_theme.dart';

/// Live-weather chip (v3 — frosted glass pill, dark text).
///
/// The pill from the reference image: `BackdropFilter` blur
/// (sigma 15), white 0.25 fill, a 1.2px white gradient border, and
/// the condition icon + temperature/city in dark charcoal ink.
/// Shows a small LIVE badge only when the data really came from the
/// Open-Meteo API ([WeatherSnapshot.isLive]). Placeholder snapshots
/// show no badge.
class WeatherChip extends StatelessWidget {
  const WeatherChip({super.key, required this.snapshot});

  final WeatherSnapshot snapshot;

  @override
  Widget build(BuildContext context) {
    return _FrostedPill(
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(snapshot.condition.icon,
              color: MoodTheme.ink, size: 18),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              snapshot.display,
              overflow: TextOverflow.ellipsis,
              style: AppFonts.jakarta(
                color: MoodTheme.ink,
                fontSize: 15,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          if (snapshot.isLive) ...[
            const SizedBox(width: 8),
            const _LiveBadge(),
          ],
        ],
      ),
    );
  }
}

/// Small green "live" marker — only rendered for real API data.
class _LiveBadge extends StatelessWidget {
  const _LiveBadge();

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 7,
          height: 7,
          decoration: const BoxDecoration(
            color: Color(0xFF22A35C),
            shape: BoxShape.circle,
          ),
        ),
        const SizedBox(width: 4),
        Text(
          'LIVE',
          style: AppFonts.jakarta(
            color: const Color(0xFF22A35C),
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
  const WeatherUnavailableChip({super.key, required this.onRetry});

  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onRetry,
      child: _FrostedPill(
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.cloud_off_outlined,
                color: MoodTheme.ink, size: 18),
            const SizedBox(width: 6),
            Text(
              'Live weather unavailable — tap to retry',
              style: AppFonts.jakarta(
                color: MoodTheme.ink,
                fontSize: 13,
                fontWeight: FontWeight.w600,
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
  const WeatherLoadingChip({super.key});

  @override
  Widget build(BuildContext context) {
    return _FrostedPill(
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.hourglass_empty,
              color: MoodTheme.ink, size: 16),
          const SizedBox(width: 8),
          Text(
            'Loading weather…',
            style: AppFonts.jakarta(
              color: MoodTheme.ink,
              fontSize: 13,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

/// The frosted glass pill shared by the three chip states: blur
/// (sigma 15), white 0.25 fill, 1.2px white gradient border.
class _FrostedPill extends StatelessWidget {
  const _FrostedPill({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(20),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 15, sigmaY: 15),
        child: Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(20),
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                Colors.white.withValues(alpha: 0.75),
                Colors.white.withValues(alpha: 0.15),
              ],
            ),
          ),
          child: Container(
            margin: const EdgeInsets.all(1.2),
            padding:
                const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(18),
              color: Colors.white.withValues(alpha: 0.25),
            ),
            child: child,
          ),
        ),
      ),
    );
  }
}

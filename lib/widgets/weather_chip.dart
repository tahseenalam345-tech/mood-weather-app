import 'package:material_ui/material_ui.dart';

import '../services/weather_service.dart';

/// Live-weather chip.
///
/// Shows the condition icon matching the live WMO weather code, and a
/// small LIVE badge only when the data really came from the Open-Meteo
/// API ([WeatherSnapshot.isLive]). Placeholder snapshots show no badge.
class WeatherChip extends StatelessWidget {
  const WeatherChip({super.key, required this.snapshot});

  final WeatherSnapshot snapshot;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      decoration: BoxDecoration(
        color: const Color(0x33FFFFFF),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: const Color(0x59FFFFFF)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(snapshot.condition.icon, color: Colors.white, size: 18),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              snapshot.display,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: Colors.white,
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
            color: Color(0xFF4ADE80),
            shape: BoxShape.circle,
          ),
        ),
        const SizedBox(width: 4),
        const Text(
          'LIVE',
          style: TextStyle(
            color: Color(0xFF4ADE80),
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
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          color: const Color(0x33FFFFFF),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: const Color(0x59FFFFFF)),
        ),
        child: const Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.cloud_off_outlined, color: Colors.white, size: 18),
            SizedBox(width: 6),
            Text(
              'Live weather unavailable — tap to retry',
              style: TextStyle(
                color: Colors.white,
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
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      decoration: BoxDecoration(
        color: const Color(0x33FFFFFF),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: const Color(0x59FFFFFF)),
      ),
      child: const Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.hourglass_empty, color: Colors.white, size: 16),
          SizedBox(width: 8),
          Text(
            'Loading weather…',
            style: TextStyle(
              color: Colors.white,
              fontSize: 13,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

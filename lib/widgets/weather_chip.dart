import 'package:material_ui/material_ui.dart';

import '../services/weather_service.dart';

/// Live-weather chip. Phase 1 shows the stub placeholder (28° Lahore);
/// Phase 3 replaces it with live Open-Meteo data. No "live" badge is
/// shown until the data is actually live (see [WeatherSnapshot.isLive]).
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
          const Icon(Icons.cloud_outlined, color: Colors.white, size: 18),
          const SizedBox(width: 6),
          Text(
            snapshot.display,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 15,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

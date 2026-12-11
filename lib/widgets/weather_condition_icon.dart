import 'package:material_ui/material_ui.dart';

import '../services/weather_service.dart';

/// Premium metallic 3D translucent condition icon (v4.14.2).
///
/// Renders the generated PNG for [condition] (golden sun, glass moon,
/// glossy clouds, blue rain drops, golden bolt — assets in
/// `assets/images/weather_icons/`), falling back to the flat Material
/// icon when the PNG is not placed yet, so a fresh pull without the
/// delivered ZIP still runs and never crashes.
class WeatherConditionIcon extends StatelessWidget {
  const WeatherConditionIcon({
    super.key,
    required this.condition,
    required this.isDay,
    required this.size,
    required this.color,
  });

  final WeatherCondition condition;
  final bool isDay;
  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: Image.asset(
        condition.iconAsset(isDay: isDay),
        width: size,
        height: size,
        fit: BoxFit.contain,
        errorBuilder: (context, _, _) =>
            Icon(condition.icon, color: color, size: size),
      ),
    );
  }
}

import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_ui/material_ui.dart';

import '../services/weather_service.dart';

/// Official Meteocons vector condition icon (v4.14.4).
///
/// Renders the @meteocons/svg-static "fill" SVG for [condition]
/// (sleek glowing sun, glass moon, layered clouds, rain drops,
/// golden bolt — assets in `assets/icons/`), falling back to the
/// flat Material icon while the SVG loads, so a fresh pull still
/// runs and never crashes.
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
      child: SvgPicture.asset(
        condition.iconAsset(isDay: isDay),
        width: size,
        height: size,
        fit: BoxFit.contain,
        placeholderBuilder: (context) =>
            Icon(condition.icon, color: color, size: size),
        errorBuilder: (context, _, _) =>
            Icon(condition.icon, color: color, size: size),
      ),
    );
  }
}

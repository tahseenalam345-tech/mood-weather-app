import 'package:flutter_test/flutter_test.dart';

import 'package:mood_weather_app/main.dart';
import 'package:mood_weather_app/services/weather_service.dart';

import 'test_helpers.dart';

/// Fixed live snapshot so widget tests never touch geolocator or the
/// network.
class _FakeWeatherService extends WeatherService {
  @override
  Future<WeatherSnapshot> currentWeather() async {
    return const WeatherSnapshot(
      temperatureC: 28,
      city: 'Lahore',
      condition: WeatherCondition.clear,
      humidity: 40,
      windKmh: 8,
      isLive: true,
    );
  }
}

void main() {
  setUpAll(mockSensorsMethodChannel);

  testWidgets('Home screen shows title and all six moods',
      (tester) async {
    await tester.pumpWidget(
        MoodWeatherApp(weatherService: _FakeWeatherService()));
    // Bounded pumps only: the weather painters run repeating
    // controllers, so pumpAndSettle would never settle.
    await tester.pump(const Duration(milliseconds: 600));

    expect(find.text('Mood Weather'), findsOneWidget);
    for (final label in [
      'Khush',
      'Udaas',
      'Ghussa',
      'Thaka Hua',
      'Pareshan',
      'Pur-Sukoon',
    ]) {
      expect(find.text(label), findsOneWidget);
    }
    expect(find.text('HOW ARE YOU FEELING TODAY?'), findsOneWidget);
    expect(find.text('Share Mood & Weather Card'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}

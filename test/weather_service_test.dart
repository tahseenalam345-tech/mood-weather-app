import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:mood_weather_app/services/weather_service.dart';

const String _forecastJson = '''
{
  "latitude": 32.79,
  "longitude": 73.93,
  "current": {
    "time": "2026-12-05T16:15",
    "temperature_2m": 14.5,
    "relative_humidity_2m": 91,
    "weather_code": 81,
    "wind_speed_10m": 11.3
  }
}
''';

const String _geocodingJson = '''
{
  "results": [
    {
      "name": "Lahore",
      "latitude": 31.5204,
      "longitude": 74.3587,
      "country_code": "PK",
      "admin1": "Punjab",
      "country": "Pakistan"
    },
    {
      "name": "Lahore",
      "latitude": 43.65,
      "longitude": -79.38,
      "country_code": "CA",
      "admin1": "Ontario",
      "country": "Canada"
    }
  ]
}
''';

Position _position(double latitude, double longitude) {
  return Position(
    latitude: latitude,
    longitude: longitude,
    timestamp: DateTime(2026, 12, 5),
    accuracy: 10,
    altitude: 0,
    altitudeAccuracy: 0,
    heading: 0,
    headingAccuracy: 0,
    speed: 0,
    speedAccuracy: 0,
  );
}

void main() {
  group('WeatherCondition.fromWmoCode', () {
    test('maps every WMO code group', () {
      expect(WeatherCondition.fromWmoCode(0), WeatherCondition.clear);
      expect(WeatherCondition.fromWmoCode(1), WeatherCondition.partlyCloudy);
      expect(WeatherCondition.fromWmoCode(2), WeatherCondition.partlyCloudy);
      expect(WeatherCondition.fromWmoCode(3), WeatherCondition.cloudy);
      expect(WeatherCondition.fromWmoCode(45), WeatherCondition.fog);
      expect(WeatherCondition.fromWmoCode(48), WeatherCondition.fog);
      expect(WeatherCondition.fromWmoCode(51), WeatherCondition.drizzle);
      expect(WeatherCondition.fromWmoCode(55), WeatherCondition.drizzle);
      expect(WeatherCondition.fromWmoCode(61), WeatherCondition.rain);
      expect(WeatherCondition.fromWmoCode(65), WeatherCondition.rain);
      expect(WeatherCondition.fromWmoCode(71), WeatherCondition.snow);
      expect(WeatherCondition.fromWmoCode(80), WeatherCondition.rain);
      expect(WeatherCondition.fromWmoCode(85), WeatherCondition.snow);
      expect(WeatherCondition.fromWmoCode(95), WeatherCondition.thunderstorm);
      expect(WeatherCondition.fromWmoCode(99), WeatherCondition.thunderstorm);
    });
  });

  group('WeatherService.weatherAt', () {
    test('parses the Open-Meteo forecast into a live snapshot', () async {
      Uri? requested;
      final MockClient client = MockClient((http.Request request) async {
        requested = request.url;
        return http.Response(_forecastJson, 200);
      });

      final WeatherService service = WeatherService(client: client);
      final WeatherSnapshot snapshot =
          await service.weatherAt(32.8161, 73.8870, 'Kharian');

      expect(requested?.host, 'api.open-meteo.com');
      expect(requested?.path, '/v1/forecast');
      expect(requested?.queryParameters['latitude'], '32.8161');
      expect(snapshot.temperatureC, 14.5);
      expect(snapshot.city, 'Kharian');
      expect(snapshot.condition, WeatherCondition.rain);
      expect(snapshot.humidity, 91);
      expect(snapshot.windKmh, 11.3);
      expect(snapshot.isLive, isTrue);
      expect(snapshot.display, '15° Kharian');
    });

    test('throws WeatherException on a non-200 response', () async {
      final MockClient client = MockClient(
          (http.Request request) async => http.Response('error', 500));
      final WeatherService service = WeatherService(client: client);
      await expectLater(
        service.weatherAt(32.8161, 73.8870, 'Kharian'),
        throwsA(isA<WeatherException>()),
      );
    });

    test('throws WeatherException on unreadable JSON', () async {
      final MockClient client = MockClient(
          (http.Request request) async => http.Response('not json', 200));
      final WeatherService service = WeatherService(client: client);
      await expectLater(
        service.weatherAt(32.8161, 73.8870, 'Kharian'),
        throwsA(isA<WeatherException>()),
      );
    });
  });

  group('WeatherService.currentWeather', () {
    test('no location falls back to Kharian', () async {
      Uri? requested;
      final MockClient client = MockClient((http.Request request) async {
        requested = request.url;
        return http.Response(_forecastJson, 200);
      });

      final WeatherService service = WeatherService(
        client: client,
        locationResolver: () async => null,
      );
      final WeatherSnapshot snapshot = await service.currentWeather();

      expect(requested?.queryParameters['latitude'], '32.8161');
      expect(snapshot.city, 'Kharian');
      expect(snapshot.isLive, isTrue);
    });

    test('device position near Lahore is named Lahore', () async {
      final MockClient client = MockClient(
          (http.Request request) async => http.Response(_forecastJson, 200));
      final WeatherService service = WeatherService(
        client: client,
        locationResolver: () async => _position(31.5204, 74.3587),
      );
      final WeatherSnapshot snapshot = await service.currentWeather();
      expect(snapshot.city, 'Lahore');
    });

    test('device position far from any listed city is "Your location"',
        () async {
      final MockClient client = MockClient(
          (http.Request request) async => http.Response(_forecastJson, 200));
      final WeatherService service = WeatherService(
        client: client,
        locationResolver: () async => _position(0, 0),
      );
      final WeatherSnapshot snapshot = await service.currentWeather();
      expect(snapshot.city, 'Your location');
    });

    test('a throwing location resolver falls back to Kharian', () async {
      final MockClient client = MockClient(
          (http.Request request) async => http.Response(_forecastJson, 200));
      final WeatherService service = WeatherService(
        client: client,
        locationResolver: () async => throw Exception('no plugin'),
      );
      final WeatherSnapshot snapshot = await service.currentWeather();
      expect(snapshot.city, 'Kharian');
    });
  });

  group('WeatherService.searchCities', () {
    test('returns only Pakistani matches', () async {
      final MockClient client = MockClient(
          (http.Request request) async => http.Response(_geocodingJson, 200));
      final WeatherService service = WeatherService(client: client);
      final List<CityResult> results =
          await service.searchCities('Lahore');
      expect(results.length, 1);
      expect(results.first.name, 'Lahore');
      expect(results.first.country, 'Pakistan');
      expect(results.first.display, 'Lahore, Punjab');
      expect(results.first.latitude, 31.5204);
    });

    test('empty query returns [] without a request', () async {
      int calls = 0;
      final MockClient client = MockClient((http.Request request) async {
        calls++;
        return http.Response('{}', 200);
      });
      final WeatherService service = WeatherService(client: client);
      expect(await service.searchCities('   '), isEmpty);
      expect(calls, 0);
    });

    test('throws WeatherException on a non-200 response', () async {
      final MockClient client = MockClient(
          (http.Request request) async => http.Response('error', 500));
      final WeatherService service = WeatherService(client: client);
      await expectLater(
        service.searchCities('Lahore'),
        throwsA(isA<WeatherException>()),
      );
    });
  });
}

import 'dart:math' as math;

/// Built-in list of Pakistani cities, used to name a device position.
///
/// Open-Meteo has no reverse-geocoding endpoint, so when the weather
/// comes from the device location we match the position to the nearest
/// known city instead of inventing a name. Coordinates are approximate
/// city centres; matching uses a 50 km radius and nearest wins.
class KnownCity {
  const KnownCity(this.name, this.admin1, this.latitude, this.longitude);

  final String name;
  final String admin1;
  final double latitude;
  final double longitude;
}

const List<KnownCity> pakistaniCities = <KnownCity>[
  KnownCity('Kharian', 'Punjab', 32.8161, 73.8870),
  KnownCity('Dinga', 'Punjab', 32.6410, 73.7210),
  KnownCity('Sarai Alamgir', 'Punjab', 32.9000, 73.7500),
  KnownCity('Gujrat', 'Punjab', 32.5738, 74.0789),
  KnownCity('Jhelum', 'Punjab', 32.9331, 73.7271),
  KnownCity('Lahore', 'Punjab', 31.5204, 74.3587),
  KnownCity('Gujranwala', 'Punjab', 32.1877, 74.1945),
  KnownCity('Sialkot', 'Punjab', 32.4945, 74.5229),
  KnownCity('Rawalpindi', 'Punjab', 33.6007, 73.0679),
  KnownCity('Islamabad', 'Islamabad', 33.6844, 73.0479),
  KnownCity('Faisalabad', 'Punjab', 31.4187, 73.0791),
  KnownCity('Multan', 'Punjab', 30.1575, 71.5249),
  KnownCity('Sargodha', 'Punjab', 32.0836, 72.6711),
  KnownCity('Bahawalpur', 'Punjab', 29.3956, 71.6722),
  KnownCity('Sahiwal', 'Punjab', 30.6776, 73.1062),
  KnownCity('Okara', 'Punjab', 30.8081, 73.4457),
  KnownCity('Kasur', 'Punjab', 31.1156, 74.4467),
  KnownCity('Sheikhupura', 'Punjab', 31.7131, 73.9783),
  KnownCity('Mandi Bahauddin', 'Punjab', 32.5860, 73.4916),
  KnownCity('Chakwal', 'Punjab', 32.9300, 72.8600),
  KnownCity('Attock', 'Punjab', 33.7666, 72.3598),
  KnownCity('Narowal', 'Punjab', 32.1020, 74.8730),
  KnownCity('Hafizabad', 'Punjab', 32.0670, 73.6830),
  KnownCity('Toba Tek Singh', 'Punjab', 30.9660, 72.4820),
  KnownCity('Chiniot', 'Punjab', 31.7216, 72.9783),
  KnownCity('Jhang', 'Punjab', 31.2781, 72.3317),
  KnownCity('Vehari', 'Punjab', 30.0450, 72.3500),
  KnownCity('Khanewal', 'Punjab', 30.2860, 71.9320),
  KnownCity('Rahim Yar Khan', 'Punjab', 28.4195, 70.3039),
  KnownCity('Dera Ghazi Khan', 'Punjab', 30.0489, 70.6455),
  KnownCity('Muzaffarabad', 'Azad Kashmir', 34.3700, 73.4700),
  KnownCity('Mirpur', 'Azad Kashmir', 33.1481, 73.7512),
  KnownCity('Kotli', 'Azad Kashmir', 33.5180, 73.9040),
  KnownCity('Rawalakot', 'Azad Kashmir', 33.8550, 73.7650),
  KnownCity('Gilgit', 'Gilgit-Baltistan', 35.9200, 74.3100),
  KnownCity('Skardu', 'Gilgit-Baltistan', 35.3000, 75.6200),
  KnownCity('Karachi', 'Sindh', 24.8607, 67.0011),
  KnownCity('Hyderabad', 'Sindh', 25.3960, 68.3578),
  KnownCity('Sukkur', 'Sindh', 27.7052, 68.8574),
  KnownCity('Larkana', 'Sindh', 27.5600, 68.2250),
  KnownCity('Peshawar', 'Khyber Pakhtunkhwa', 34.0151, 71.5249),
  KnownCity('Mardan', 'Khyber Pakhtunkhwa', 34.1989, 72.0404),
  KnownCity('Abbottabad', 'Khyber Pakhtunkhwa', 34.1688, 73.2213),
  KnownCity('Mansehra', 'Khyber Pakhtunkhwa', 34.3310, 73.1990),
  KnownCity('Mingora', 'Khyber Pakhtunkhwa', 34.7717, 72.3600),
  KnownCity('Kohat', 'Khyber Pakhtunkhwa', 33.5880, 71.4420),
  KnownCity('Dera Ismail Khan', 'Khyber Pakhtunkhwa', 31.8310, 70.9010),
  KnownCity('Bannu', 'Khyber Pakhtunkhwa', 32.9860, 70.6040),
  KnownCity('Nowshera', 'Khyber Pakhtunkhwa', 34.0100, 71.9800),
  KnownCity('Haripur', 'Khyber Pakhtunkhwa', 33.9990, 72.9340),
  KnownCity('Chitral', 'Khyber Pakhtunkhwa', 35.8510, 71.7860),
  KnownCity('Quetta', 'Balochistan', 30.1798, 66.9750),
  KnownCity('Gwadar', 'Balochistan', 25.1210, 62.3250),
  KnownCity('Turbat', 'Balochistan', 26.0020, 63.0500),
  KnownCity('Khuzdar', 'Balochistan', 27.8000, 66.6100),
  KnownCity('Zhob', 'Balochistan', 31.3410, 68.9400),
  KnownCity('Chaman', 'Balochistan', 30.9170, 66.4520),
];

/// Nearest known city within [maxKm] of the position, or null when the
/// position is further than that from every listed city.
KnownCity? nearestKnownCity(double latitude, double longitude,
    {double maxKm = 50}) {
  KnownCity? best;
  double bestKm = maxKm;
  for (final KnownCity city in pakistaniCities) {
    final double km = _haversineKm(
        latitude, longitude, city.latitude, city.longitude);
    if (km < bestKm) {
      bestKm = km;
      best = city;
    }
  }
  return best;
}

double _haversineKm(
    double lat1, double lon1, double lat2, double lon2) {
  const double earthRadiusKm = 6371;
  final double dLat = _toRadians(lat2 - lat1);
  final double dLon = _toRadians(lon2 - lon1);
  final double a = math.sin(dLat / 2) * math.sin(dLat / 2) +
      math.cos(_toRadians(lat1)) *
          math.cos(_toRadians(lat2)) *
          math.sin(dLon / 2) *
          math.sin(dLon / 2);
  return 2 * earthRadiusKm * math.asin(math.sqrt(a));
}

double _toRadians(double degrees) => degrees * math.pi / 180;

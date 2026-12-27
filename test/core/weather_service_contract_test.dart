import 'package:flutter_test/flutter_test.dart';
import 'package:taung_thu_meit_swe/core/services/location/myanmar_locations.dart';
import 'package:taung_thu_meit_swe/core/services/weather/weather_service.dart';

void runWeatherServiceContractTests(
  String name,
  WeatherService Function() createService,
) {
  group('WeatherService contract ($name)', () {
    test('returns a valid WeatherSnapshot for coordinates', () async {
      final service = createService();
      final snapshot = await service.forLocation(FarmLocation.fallback);

      expect(snapshot.temperatureCelsius, isA<double>());
      expect(snapshot.weatherCode, isA<int>());
      expect(snapshot.fetchedAt.isUtc, isTrue);
    });
  });
}

void main() {
  runWeatherServiceContractTests(
    'FakeWeatherService',
    () => FakeWeatherService(),
  );
}

import '../../models/weather_snapshot.dart';
import '../location/myanmar_locations.dart';

abstract class WeatherService {
  Future<WeatherSnapshot> forLocation(FarmLocation location);
}

/// Used for tests, or when OPEN-METEO fails and you want a placeholder.
/// Returns a fixed 29.5°C — clearly marked isFromCache so the UI can tell.
class FakeWeatherService implements WeatherService {
  @override
  Future<WeatherSnapshot> forLocation(FarmLocation location) async {
    return WeatherSnapshot(
      temperatureCelsius: 29.5,
      weatherCode: 0,
      fetchedAt: DateTime.now().toUtc(),
      isFromCache: true,
    );
  }
}

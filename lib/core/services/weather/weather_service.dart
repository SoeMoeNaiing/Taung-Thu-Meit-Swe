import '../../models/weather_snapshot.dart';

abstract class WeatherService {
  Future<WeatherSnapshot> forLocation(double lat, double lng);
}

class FakeWeatherService implements WeatherService {
  @override
  Future<WeatherSnapshot> forLocation(double lat, double lng) async {
    return WeatherSnapshot(
      temperatureCelsius: 29.5,
      weatherCode: 1,
      fetchedAt: DateTime.now().toUtc(),
    );
  }
}

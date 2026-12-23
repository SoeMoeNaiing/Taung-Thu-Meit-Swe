import 'package:dio/dio.dart';

import '../../models/weather_snapshot.dart';
import '../location/myanmar_locations.dart';
import 'weather_service.dart';

class OpenMeteoWeatherService implements WeatherService {
  OpenMeteoWeatherService(this._dio);
  final Dio _dio;

  static const String _url = 'https://api.open-meteo.com/v1/forecast';

  @override
  Future<WeatherSnapshot> forLocation(FarmLocation location) async {
    final res = await _dio.get<Map<String, dynamic>>(
      _url,
      queryParameters: {
        'latitude': location.lat,
        'longitude': location.lng,
        'current': 'temperature_2m,weather_code',
        'daily': 'precipitation_probability_max',
        'forecast_days': 1,
        'timezone': 'auto',
      },
      options: Options(receiveTimeout: const Duration(seconds: 15)),
    );
    final data = res.data;
    if (data == null) {
      throw StateError('Open-Meteo returned empty body');
    }
    return WeatherSnapshot.fromOpenMeteo(data);
  }
}

import 'package:dio/dio.dart';

import '../../models/weather_snapshot.dart';
import 'weather_service.dart';

class OpenMeteoWeatherService implements WeatherService {
  OpenMeteoWeatherService({
    Dio? dio,
    this.endpoint = 'https://api.open-meteo.com/v1/forecast',
    this.timezone = 'Asia/Yangon',
  }) : _dio = dio ?? Dio();

  final Dio _dio;
  final String endpoint;
  final String timezone;

  @override
  Future<WeatherSnapshot> forLocation(double lat, double lng) async {
    final response = await _dio.get(
      endpoint,
      queryParameters: <String, dynamic>{
        'latitude': lat,
        'longitude': lng,
        'current': 'temperature_2m,weather_code',
        'timezone': timezone,
      },
    );

    final data = response.data;
    if (data is! Map<String, dynamic>) {
      throw StateError('Invalid response payload from Open-Meteo');
    }

    return WeatherSnapshot.fromOpenMeteo(data);
  }
}

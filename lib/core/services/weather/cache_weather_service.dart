import 'dart:convert';

import '../../models/weather_snapshot.dart';
import 'weather_service.dart';

typedef ReadCachedString = Future<String?> Function(String key);
typedef WriteCachedString = Future<void> Function(String key, String value);

class CacheWeatherService implements WeatherService {
  CacheWeatherService({
    required this._delegate,
    required this._readString,
    required this._writeString,
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now;

  final WeatherService _delegate;
  final ReadCachedString _readString;
  final WriteCachedString _writeString;
  final DateTime Function() _clock;

  String _cacheKey(double lat, double lng) =>
      'weather_snapshot_v2_${lat.toStringAsFixed(2)}_${lng.toStringAsFixed(2)}';

  @override
  Future<WeatherSnapshot> forLocation(double lat, double lng) async {
    final key = _cacheKey(lat, lng);
    try {
      final fresh = await _delegate.forLocation(lat, lng);
      await _writeString(
        key,
        jsonEncode({
          'temp': fresh.temperatureCelsius,
          'code': fresh.weatherCode,
          'fetchedAt': _clock().toIso8601String(),
        }),
      );
      return fresh;
    } catch (_) {
      final cachedRaw = await _readString(key);
      if (cachedRaw == null || cachedRaw.isEmpty) rethrow;
      final map = jsonDecode(cachedRaw) as Map<String, dynamic>;
      return WeatherSnapshot(
        temperatureCelsius: (map['temp'] as num).toDouble(),
        weatherCode: (map['code'] as num).toInt(),
        fetchedAt: DateTime.parse(map['fetchedAt'] as String),
        isFromCache: true,
      );
    }
  }
}

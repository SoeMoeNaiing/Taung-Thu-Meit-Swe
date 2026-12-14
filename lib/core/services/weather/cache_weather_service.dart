import '../../models/weather_snapshot.dart';
import 'weather_service.dart';

class CacheWeatherService implements WeatherService {
  CacheWeatherService({
    required this.delegate,
    required this.readString,
    required this.writeString,
    this.cacheKey = 'cached_weather_snapshot_v1',
  });

  final WeatherService delegate;
  final Future<String?> Function(String key) readString;
  final Future<bool> Function(String key, String value) writeString;
  final String cacheKey;

  @override
  Future<WeatherSnapshot> forLocation(double lat, double lng) async {
    try {
      final fresh = await delegate.forLocation(lat, lng);
      await writeString(cacheKey, fresh.encode());
      return fresh.copyWith(isFromCache: false);
    } catch (_) {
      final cachedRaw = await readString(cacheKey);
      final cached = WeatherSnapshot.tryDecode(cachedRaw, isFromCache: true);
      if (cached != null) {
        return cached;
      }
      rethrow;
    }
  }
}

import '../../models/weather_snapshot.dart';
import '../location/myanmar_locations.dart';
import 'weather_service.dart';

class CacheWeatherService implements WeatherService {
  CacheWeatherService({
    required this.inner,
    required this.readCache,
    required this.writeCache,
  });

  final WeatherService inner;
  final Future<String?> Function() readCache;
  final Future<void> Function(String) writeCache;

  static const int _cacheMinutes = 30;

  @override
  Future<WeatherSnapshot> forLocation(FarmLocation location) async {
    String? raw;
    try {
      raw = await readCache();
    } catch (_) {
      raw = null;
    }

    WeatherSnapshot? cached;
    if (raw != null && raw.isNotEmpty) {
      cached = WeatherSnapshot.tryDecode(raw, isFromCache: true);
    }

    final fresh =
        cached != null &&
        DateTime.now().toUtc().difference(cached.fetchedAt).inMinutes <
            _cacheMinutes;
    if (fresh) return cached;

    try {
      final result = await inner.forLocation(location);
      try {
        await writeCache(result.encode());
      } catch (_) {}
      return result;
    } catch (e) {
      if (cached != null) return cached;
      rethrow;
    }
  }
}

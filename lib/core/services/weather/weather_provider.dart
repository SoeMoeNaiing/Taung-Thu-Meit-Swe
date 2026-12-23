import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:taung_thu_meit_swe/core/i18n/locale_controller.dart';

import '../../models/weather_snapshot.dart';
import '../location/location_provider.dart';
import 'cache_weather_service.dart';
import 'open_meteo_weather_service.dart';
import 'weather_service.dart';

/// Cache key — v2 so the old hardcoded 29.5 entry is ignored.
const String _kWeatherCacheKey = 'weather_cache_v2';

final _weatherInnerProvider = Provider<WeatherService>((ref) {
  return OpenMeteoWeatherService(Dio());
});

final liveWeatherServiceProvider = Provider<WeatherService>(
  (ref) => ref.watch(_weatherInnerProvider),
);

final weatherServiceProvider = Provider<WeatherService>((ref) {
  final prefs = ref.watch(sharedPreferencesProvider);
  return CacheWeatherService(
    inner: ref.watch(_weatherInnerProvider),
    readCache: () async => prefs.getString(_kWeatherCacheKey),
    writeCache: (v) async {
      await prefs.setString(_kWeatherCacheKey, v);
    },
  );
});

final currentWeatherProvider = FutureProvider<WeatherSnapshot>((ref) async {
  final location = ref.watch(farmLocationControllerProvider).location;
  return ref.watch(weatherServiceProvider).forLocation(location);
});

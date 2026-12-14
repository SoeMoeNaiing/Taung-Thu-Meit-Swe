import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../flags/feature_flags.dart';
import '../../i18n/locale_controller.dart';
import '../../models/weather_snapshot.dart';
import '../location/location_provider.dart';
import 'cache_weather_service.dart';
import 'open_meteo_weather_service.dart';
import 'weather_service.dart';

final weatherServiceProvider = Provider<WeatherService>((ref) {
  if (!FeatureFlags.realWeather) {
    return FakeWeatherService();
  }
  final prefs = ref.watch(sharedPreferencesProvider);
  return CacheWeatherService(
    delegate: OpenMeteoWeatherService(),
    readString: (key) async => prefs.getString(key),
    writeString: (key, value) => prefs.setString(key, value),
  );
});

final currentWeatherProvider = FutureProvider.autoDispose<WeatherSnapshot>((
  ref,
) async {
  final service = ref.watch(weatherServiceProvider);
  final loc = ref.watch(farmLocationControllerProvider).location;
  return service.forLocation(loc.lat, loc.lng);
});

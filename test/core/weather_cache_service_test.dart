import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taung_thu_meit_swe/core/models/weather_snapshot.dart';
import 'package:taung_thu_meit_swe/core/services/location/myanmar_locations.dart';
import 'package:taung_thu_meit_swe/core/services/weather/cache_weather_service.dart';
import 'package:taung_thu_meit_swe/core/services/weather/open_meteo_weather_service.dart';
import 'package:taung_thu_meit_swe/core/services/weather/weather_service.dart';

class _StubHttpClientAdapter implements HttpClientAdapter {
  _StubHttpClientAdapter(this._handler);

  final Future<ResponseBody> Function(RequestOptions options) _handler;

  @override
  void close({bool force = false}) {}

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<List<int>>? requestStream,
    Future<void>? cancelFuture,
  ) => _handler(options);
}

class _AlwaysFailingWeatherService implements WeatherService {
  @override
  Future<WeatherSnapshot> forLocation(FarmLocation location) async {
    throw StateError('Network down');
  }
}

void main() {
  test(
    'OpenMeteoWeatherService sends expected query params and parses snapshot',
    () async {
      Uri? capturedUri;
      final dio = Dio()
        ..httpClientAdapter = _StubHttpClientAdapter((options) async {
          capturedUri = options.uri;
          const payload =
              '{"current":{"temperature_2m":31.2,"weather_code":2}}';
          return ResponseBody.fromString(
            payload,
            200,
            headers: {
              Headers.contentTypeHeader: [Headers.jsonContentType],
            },
          );
        });

      const location = FarmLocation(lat: 18.94, lng: 96.43, isGps: false);
      final service = OpenMeteoWeatherService(dio);
      final snap = await service.forLocation(location);

      expect(snap.temperatureCelsius, 31.2);
      expect(snap.weatherCode, 2);
      expect(snap.isFromCache, isFalse);
      expect(capturedUri?.queryParameters['latitude'], '18.94');
      expect(capturedUri?.queryParameters['longitude'], '96.43');
      expect(
        capturedUri?.queryParameters['current'],
        'temperature_2m,weather_code',
      );
      expect(capturedUri?.queryParameters['timezone'], 'auto');
    },
  );

  test(
    'CacheWeatherService caches fresh result and serves cached on failure',
    () async {
      const location = FarmLocation(lat: 18.94, lng: 96.43, isGps: false);
      final storage = <String, String>{};
      var failDelegate = false;

      final primary = CacheWeatherService(
        inner: _FailingOrOkService(() => failDelegate),
        readCache: () async => storage['weather'],
        writeCache: (value) async {
          storage['weather'] = value;
        },
      );

      final first = await primary.forLocation(location);
      expect(first.temperatureCelsius, 28.4);
      expect(first.isFromCache, isFalse);

      failDelegate = true;
      final offline = await primary.forLocation(location);
      expect(offline.temperatureCelsius, 28.4);
      expect(offline.isFromCache, isTrue);

      final coldCacheService = CacheWeatherService(
        inner: _AlwaysFailingWeatherService(),
        readCache: () async => null,
        writeCache: (_) async {},
      );
      expect(
        () => coldCacheService.forLocation(location),
        throwsA(isA<StateError>()),
      );
    },
  );
}

class _FailingOrOkService implements WeatherService {
  _FailingOrOkService(this._shouldFail);
  final bool Function() _shouldFail;

  @override
  Future<WeatherSnapshot> forLocation(FarmLocation location) async {
    if (_shouldFail()) {
      throw StateError('Offline');
    }
    return WeatherSnapshot(
      temperatureCelsius: 28.4,
      weatherCode: 0,
      fetchedAt: DateTime.now().toUtc(),
    );
  }
}

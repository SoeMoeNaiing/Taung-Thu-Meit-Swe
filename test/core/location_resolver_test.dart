import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:taung_thu_meit_swe/core/i18n/locale_controller.dart';
import 'package:taung_thu_meit_swe/core/services/location/location_provider.dart';
import 'package:taung_thu_meit_swe/core/services/location/location_resolver.dart';
import 'package:taung_thu_meit_swe/core/services/location/myanmar_locations.dart';

class _FakeAdapter implements HttpClientAdapter {
  _FakeAdapter(this.handler);

  final Future<ResponseBody> Function(RequestOptions options) handler;
  int calls = 0;
  RequestOptions? lastOptions;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<List<int>>? requestStream,
    Future<void>? cancelFuture,
  ) {
    calls++;
    lastOptions = options;
    return handler(options);
  }

  @override
  void close({bool force = false}) {}
}

ResponseBody _jsonBody(Map<String, dynamic> body) {
  return ResponseBody.fromString(
    jsonEncode(body),
    200,
    headers: {
      Headers.contentTypeHeader: [Headers.jsonContentType],
    },
  );
}

Dio _dioWith(_FakeAdapter adapter) {
  return Dio()..httpClientAdapter = adapter;
}

void main() {
  test('offline gazetteer matches the nearest Myanmar town and falls back to coordinates', () {
    final near = offlinePlaceAt(18.942134, 96.4378);
    expect(near.townId, 'taungoo');
    expect(near.regionId, 'bago');
    expect(near.townEn, 'Taungoo');
    expect(near.regionEn, 'Bago Region');
    expect(near.townMy, 'တောင်ငူ');
    expect(near.regionMy, 'ပဲခူးတိုင်းဒေသကြီး');
    expect(near.source, 'offline');
    expect(near.distanceKm, isNotNull);
    expect(near.distanceKm!, lessThan(5));
    expect(near.hasName, isTrue);

    final mandalay = offlinePlaceAt(21.9588, 96.0891);
    expect(mandalay.townId, 'mandalay_city');
    expect(mandalay.regionId, 'mandalay');
    expect(mandalay.townEn, 'Mandalay');

    final far = offlinePlaceAt(21.3, 92.9);
    expect(far.townId, isNull);
    expect(far.regionId, isNull);
    expect(far.hasName, isFalse);
    expect(far.source, 'coordinates');
    expect(far.distanceKm, greaterThan(kNearestTownRadiusKm));

    final strict = offlinePlaceAt(18.942134, 96.4378, maxKm: 0.05);
    expect(strict.townId, isNull);
    expect(strict.source, 'coordinates');
    expect(strict.distanceKm, near.distanceKm);
  });

  test('distanceKmBetween computes great-circle distances', () {
    expect(distanceKmBetween(18.94, 96.43, 18.94, 96.43), 0);
    expect(distanceKmBetween(0, 0, 0, 1), closeTo(111.19, 0.5));
    final taungooToMandalay = distanceKmBetween(
      18.9430,
      96.4337,
      21.9588,
      96.0891,
    );
    expect(taungooToMandalay, inInclusiveRange(320, 350));
  });

  test(
    'farm location labels distinguish manual, GPS and online-only places',
    () {
      const manual = FarmLocation(
        lat: 18.8246,
        lng: 95.2222,
        isGps: false,
        regionId: 'bago',
        townId: 'pyay',
      );
      expect(farmLocationLabel(manual, isMyanmar: false), 'Pyay • Bago Region');
      expect(
        farmLocationLabel(manual, isMyanmar: true),
        'ပြည် • ပဲခူးတိုင်းဒေသကြီး',
      );
      expect(farmLocationPlaceLabel(manual, isMyanmar: false), 'Pyay');
      expect(farmLocationPlaceLabel(manual, isMyanmar: true), 'ပြည်');

      const gps = FarmLocation(
        lat: 18.942134,
        lng: 96.4378,
        isGps: true,
        regionId: 'bago',
        townId: 'taungoo',
      );
      expect(
        farmLocationLabel(gps, isMyanmar: false),
        'Near Taungoo • Bago Region',
      );
      expect(
        farmLocationLabel(gps, isMyanmar: true),
        'တောင်ငူ အနီး • ပဲခူးတိုင်းဒေသကြီး',
      );
      expect(farmLocationPlaceLabel(gps, isMyanmar: false), 'Taungoo');
      expect(farmLocationPlaceLabel(gps, isMyanmar: true), 'တောင်ငူ');

      const onlineOnly = FarmLocation(
        lat: 21.3,
        lng: 92.9,
        isGps: true,
        placeEn: 'Hakha • Chin State',
        placeMy: 'ဟားခါး • ချင်းပြည်နယ်',
      );
      expect(
        farmLocationLabel(onlineOnly, isMyanmar: false),
        'Hakha • Chin State (GPS)',
      );
      expect(
        farmLocationLabel(onlineOnly, isMyanmar: true),
        'ဟားခါး • ချင်းပြည်နယ် (GPS)',
      );
      expect(farmLocationPlaceLabel(onlineOnly, isMyanmar: false), 'Hakha');
      expect(farmLocationPlaceLabel(onlineOnly, isMyanmar: true), 'ဟားခါး');

      const noName = FarmLocation(lat: 10, lng: 20, isGps: true);
      expect(farmLocationLabel(noName, isMyanmar: false), 'GPS (10.00, 20.00)');
      expect(farmLocationLabel(noName, isMyanmar: true), 'GPS (10.00, 20.00)');
      expect(farmLocationPlaceLabel(noName, isMyanmar: false), '10.00, 20.00');
    },
  );

  test('LocationResolver falls back offline, caches the result and skips the network on cache hits', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final failing = _FakeAdapter((options) async {
      throw DioException(
        requestOptions: options,
        type: DioExceptionType.connectionError,
        message: 'offline',
      );
    });
    final resolver = LocationResolver(
      prefs,
      _dioWith(failing),
      timeout: const Duration(milliseconds: 50),
    );

    final place = await resolver.resolve(18.942134, 96.4378);
    expect(failing.calls, 1);
    expect(place.townId, 'taungoo');
    expect(place.regionId, 'bago');
    expect(place.source, 'offline');

    final raw = prefs.getString('farm_resolved_place_v1_18.94_96.44');
    expect(raw, isNotNull);
    final decoded = jsonDecode(raw!) as Map<String, dynamic>;
    expect(decoded['savedAt'], isA<int>());
    expect((decoded['place'] as Map<String, dynamic>)['townId'], 'taungoo');

    final online = _FakeAdapter(
      (options) async =>
          _jsonBody({'city': 'Hakha', 'principalSubdivision': 'Chin State'}),
    );
    final second = LocationResolver(prefs, _dioWith(online));
    final cached = await second.resolve(18.942134, 96.4378);
    expect(cached.townId, 'taungoo');
    expect(cached.townEn, 'Taungoo');
    expect(online.calls, 0);
  });

  test(
    'online reverse geocoder refines a known town with localized names',
    () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final adapter = _FakeAdapter(
        (options) async => _jsonBody({
          'city': 'Taungoo Township',
          'principalSubdivision': 'Bago Region',
        }),
      );
      final resolver = LocationResolver(prefs, _dioWith(adapter));

      final place = await resolver.resolve(18.942134, 96.4378);
      expect(adapter.calls, 1);
      final query = adapter.lastOptions!.uri.queryParameters;
      expect(
        adapter.lastOptions!.uri.toString(),
        contains('reverse-geocode-client'),
      );
      expect(query['latitude'], '18.942134');
      expect(query['longitude'], '96.4378');
      expect(query['localityLanguage'], 'en');

      expect(place.source, 'online');
      expect(place.townId, 'taungoo');
      expect(place.regionId, 'bago');
      expect(place.townEn, 'Taungoo');
      expect(place.townMy, 'တောင်ငူ');
      expect(place.regionEn, 'Bago Region');
      expect(place.regionMy, 'ပဲခူးတိုင်းဒေသကြီး');
      expect(place.distanceKm, lessThan(5));
    },
  );

  test(
    'online-only places outside the gazetteer keep their resolved names',
    () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final adapter = _FakeAdapter(
        (options) async =>
            _jsonBody({'city': 'Hakha', 'principalSubdivision': 'Chin State'}),
      );
      final resolver = LocationResolver(prefs, _dioWith(adapter));

      final place = await resolver.resolve(21.3, 92.9);
      expect(place.source, 'online');
      expect(place.townId, isNull);
      expect(place.regionId, isNull);
      expect(place.townEn, 'Hakha');
      expect(place.townMy, 'Hakha');
      expect(place.regionEn, 'Chin State');
      expect(place.regionMy, 'Chin State');
      expect(place.hasName, isTrue);
    },
  );

  test(
    'nearby online result keeps the localized gazetteer town/region',
    () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final adapter = _FakeAdapter(
        (options) async => _jsonBody({
          'city': 'Ward 3',
          'principalSubdivision': 'Some Division',
        }),
      );
      final resolver = LocationResolver(prefs, _dioWith(adapter));

      final place = await resolver.resolve(18.942134, 96.4378);
      expect(place.source, 'online');
      expect(place.townId, 'taungoo');
      expect(place.regionId, 'bago');
      expect(place.townEn, 'Taungoo');
      expect(place.townMy, 'တောင်ငူ');
    },
  );

  test('empty online response falls back offline', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final adapter = _FakeAdapter((options) async => _jsonBody({}));
    final resolver = LocationResolver(prefs, _dioWith(adapter));

    final place = await resolver.resolve(18.942134, 96.4378);
    expect(adapter.calls, 1);
    expect(place.townId, 'taungoo');
    expect(place.source, 'offline');
  });

  test('stale coordinate-only cache is retried online', () async {
    SharedPreferences.setMockInitialValues({
      'farm_resolved_place_v1_21.30_92.90': jsonEncode({
        'savedAt': 0,
        'place': {'source': 'coordinates', 'distanceKm': 180.0},
      }),
    });
    final prefs = await SharedPreferences.getInstance();
    final adapter = _FakeAdapter(
      (options) async =>
          _jsonBody({'city': 'Hakha', 'principalSubdivision': 'Chin State'}),
    );
    final resolver = LocationResolver(prefs, _dioWith(adapter));

    final place = await resolver.resolve(21.3, 92.9);
    expect(adapter.calls, 1);
    expect(place.source, 'online');
    expect(place.townEn, 'Hakha');
  });

  test('GPS saves resolved place names and restores them on restart', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final container = ProviderContainer(
      overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
    );
    addTearDown(container.dispose);

    expect(
      container.read(farmLocationControllerProvider).hasCompletedOnboarding,
      isFalse,
    );
    final region = regionById('bago');
    final town = townById(region, 'taungoo');
    final place = ResolvedPlace.fromTown(town, region, 0.4, source: 'online');

    await container
        .read(farmLocationControllerProvider.notifier)
        .useGpsCoordinates(lat: 18.942134, lng: 96.4378, place: place);

    final state = container.read(farmLocationControllerProvider);
    expect(state.hasCompletedOnboarding, isTrue);
    expect(state.location.isGps, isTrue);
    expect(state.location.regionId, 'bago');
    expect(state.location.townId, 'taungoo');
    expect(state.location.placeEn, 'Taungoo • Bago Region');
    expect(state.location.placeMy, 'တောင်ငူ • ပဲခူးတိုင်းဒေသကြီး');
    expect(
      farmLocationLabel(state.location, isMyanmar: false),
      'Near Taungoo • Bago Region',
    );
    expect(prefs.getBool('farm_location_onboarding_done_v1'), isTrue);
    expect(prefs.getBool('farm_location_is_gps_v1'), isTrue);
    expect(prefs.getString('farm_location_region_id_v1'), 'bago');
    expect(prefs.getString('farm_location_town_id_v1'), 'taungoo');
    expect(
      prefs.getString('farm_location_place_en_v1'),
      'Taungoo • Bago Region',
    );
    expect(prefs.getDouble('farm_location_lat_v1'), 18.942134);

    final restoredContainer = ProviderContainer(
      overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
    );
    addTearDown(restoredContainer.dispose);
    final restored = restoredContainer.read(farmLocationControllerProvider);
    expect(restored.hasCompletedOnboarding, isTrue);
    expect(restored.location.isGps, isTrue);
    expect(restored.location.lat, 18.942134);
    expect(restored.location.lng, 96.4378);
    expect(restored.location.regionId, 'bago');
    expect(restored.location.townId, 'taungoo');
    expect(restored.location.placeEn, 'Taungoo • Bago Region');
    expect(restored.location.placeMy, 'တောင်ငူ • ပဲခူးတိုင်းဒေသကြီး');
  });

  test(
    'GPS with an online-only or unnamed point updates stored place fields',
    () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final container = ProviderContainer(
        overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
      );
      addTearDown(container.dispose);
      final controller = container.read(
        farmLocationControllerProvider.notifier,
      );

      await controller.useGpsCoordinates(
        lat: 21.3,
        lng: 92.9,
        place: const ResolvedPlace(
          townEn: 'Hakha',
          townMy: 'ဟားခါး',
          regionEn: 'Chin State',
          regionMy: 'ချင်းပြည်နယ်',
          source: 'online',
        ),
      );
      final online = container.read(farmLocationControllerProvider).location;
      expect(online.regionId, isNull);
      expect(online.townId, isNull);
      expect(online.placeEn, 'Hakha • Chin State');
      expect(online.placeMy, 'ဟားခါး • ချင်းပြည်နယ်');
      expect(
        farmLocationLabel(online, isMyanmar: false),
        'Hakha • Chin State (GPS)',
      );
      expect(prefs.getString('farm_location_region_id_v1'), isNull);
      expect(prefs.getString('farm_location_town_id_v1'), isNull);
      expect(
        prefs.getString('farm_location_place_en_v1'),
        'Hakha • Chin State',
      );
      expect(
        prefs.getString('farm_location_place_my_v1'),
        'ဟားခါး • ချင်းပြည်နယ်',
      );

      // GPS without a resolved place clears previously saved place names.
      await controller.useGpsCoordinates(lat: 10, lng: 20);
      final bare = container.read(farmLocationControllerProvider).location;
      expect(bare.isGps, isTrue);
      expect(bare.regionId, isNull);
      expect(bare.townId, isNull);
      expect(bare.placeEn, isNull);
      expect(bare.placeMy, isNull);
      expect(farmLocationLabel(bare, isMyanmar: false), 'GPS (10.00, 20.00)');
      expect(prefs.getString('farm_location_region_id_v1'), isNull);
      expect(prefs.getString('farm_location_town_id_v1'), isNull);
      expect(prefs.getString('farm_location_place_en_v1'), isNull);
      expect(prefs.getString('farm_location_place_my_v1'), isNull);

      // Manual selection clears online place names and GPS mode.
      await controller.selectRegionAndTown(regionId: 'bago', townId: 'pyay');
      final manual = container.read(farmLocationControllerProvider).location;
      expect(manual.isGps, isFalse);
      expect(manual.regionId, 'bago');
      expect(manual.townId, 'pyay');
      expect(manual.placeEn, isNull);
      expect(manual.placeMy, isNull);
      expect(farmLocationLabel(manual, isMyanmar: false), 'Pyay • Bago Region');
      expect(prefs.getBool('farm_location_is_gps_v1'), isFalse);
      expect(prefs.getString('farm_location_place_en_v1'), isNull);

      await controller.reopenSetup();
      expect(
        container.read(farmLocationControllerProvider).hasCompletedOnboarding,
        isFalse,
      );
      expect(prefs.getBool('farm_location_onboarding_done_v1'), isFalse);
      await controller.markOnboardingCompleteWithoutChange();
      expect(
        container.read(farmLocationControllerProvider).hasCompletedOnboarding,
        isTrue,
      );
      expect(prefs.getBool('farm_location_onboarding_done_v1'), isTrue);
    },
  );
}

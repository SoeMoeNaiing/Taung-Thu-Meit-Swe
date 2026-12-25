import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:taung_thu_meit_swe/core/i18n/locale_controller.dart';
import 'package:taung_thu_meit_swe/core/services/location/location_provider.dart';
import 'package:taung_thu_meit_swe/core/services/location/myanmar_locations.dart';

Future<({ProviderContainer container, SharedPreferences prefs})> _setUp(
  Map<String, Object> initial,
) async {
  SharedPreferences.setMockInitialValues(initial);
  final prefs = await SharedPreferences.getInstance();
  final container = ProviderContainer(
    overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
  );
  addTearDown(container.dispose);
  return (container: container, prefs: prefs);
}

void main() {
  test('restoreProfile applies a valid GPS profile and persists it', () async {
    final (:container, :prefs) = await _setUp({});
    final controller = container.read(farmLocationControllerProvider.notifier);

    await controller.restoreProfile(
      regionId: 'bago',
      townId: 'taungoo',
      isGps: true,
      latitude: 18.942134,
      longitude: 96.4378,
      placeEn: 'Taungoo • Bago Region',
      placeMy: 'တောင်ငူ • ပဲခူးတိုင်းဒေသကြီး',
    );

    final state = container.read(farmLocationControllerProvider);
    expect(state.hasCompletedOnboarding, isTrue);
    expect(state.location.isGps, isTrue);
    expect(state.location.lat, 18.942134);
    expect(state.location.lng, 96.4378);
    expect(state.location.regionId, 'bago');
    expect(state.location.townId, 'taungoo');
    expect(state.location.placeEn, 'Taungoo • Bago Region');
    expect(state.location.placeMy, 'တောင်ငူ • ပဲခူးတိုင်းဒေသကြီး');

    expect(prefs.getBool('farm_location_onboarding_done_v1'), isTrue);
    expect(prefs.getBool('farm_location_is_gps_v1'), isTrue);
    expect(prefs.getDouble('farm_location_lat_v1'), 18.942134);
    expect(prefs.getDouble('farm_location_lng_v1'), 96.4378);
    expect(prefs.getString('farm_location_region_id_v1'), 'bago');
    expect(prefs.getString('farm_location_town_id_v1'), 'taungoo');
    expect(
      prefs.getString('farm_location_place_en_v1'),
      'Taungoo • Bago Region',
    );
    expect(
      prefs.getString('farm_location_place_my_v1'),
      'တောင်ငူ • ပဲခူးတိုင်းဒေသကြီး',
    );
  });

  test('restoreProfile GPS without place fields clears stale names', () async {
    final (:container, :prefs) = await _setUp({});
    final controller = container.read(farmLocationControllerProvider.notifier);

    await controller.restoreProfile(
      regionId: 'bago',
      townId: 'taungoo',
      isGps: true,
      latitude: 18.942134,
      longitude: 96.4378,
      placeEn: 'Taungoo • Bago Region',
      placeMy: 'တောင်ငူ • ပဲခူးတိုင်းဒေသကြီး',
    );
    await controller.restoreProfile(
      isGps: true,
      latitude: 21.3,
      longitude: 92.9,
    );

    final state = container.read(farmLocationControllerProvider);
    expect(state.hasCompletedOnboarding, isTrue);
    expect(state.location.isGps, isTrue);
    expect(state.location.lat, 21.3);
    expect(state.location.lng, 92.9);
    expect(state.location.regionId, isNull);
    expect(state.location.townId, isNull);
    expect(state.location.placeEn, isNull);
    expect(state.location.placeMy, isNull);

    expect(prefs.getString('farm_location_region_id_v1'), isNull);
    expect(prefs.getString('farm_location_town_id_v1'), isNull);
    expect(prefs.getString('farm_location_place_en_v1'), isNull);
    expect(prefs.getString('farm_location_place_my_v1'), isNull);
  });

  test(
    'restoreProfile applies a manual town and clears GPS metadata',
    () async {
      final (:container, :prefs) = await _setUp({});
      final controller = container.read(
        farmLocationControllerProvider.notifier,
      );
      final town = findTownById('taungoo')!;

      await controller.restoreProfile(
        regionId: 'bago',
        townId: 'taungoo',
        isGps: true,
        latitude: 18.942134,
        longitude: 96.4378,
        placeEn: 'Taungoo • Bago Region',
        placeMy: 'တောင်ငူ • ပဲခူးတိုင်းဒေသကြီး',
      );
      await controller.restoreProfile(regionId: 'bago', townId: 'taungoo');

      final state = container.read(farmLocationControllerProvider);
      expect(state.hasCompletedOnboarding, isTrue);
      expect(state.location.isGps, isFalse);
      expect(state.location.lat, town.lat);
      expect(state.location.lng, town.lng);
      expect(state.location.regionId, 'bago');
      expect(state.location.townId, 'taungoo');
      expect(state.location.placeEn, isNull);
      expect(state.location.placeMy, isNull);

      expect(prefs.getBool('farm_location_is_gps_v1'), isFalse);
      expect(prefs.getBool('farm_location_onboarding_done_v1'), isTrue);
      expect(prefs.getDouble('farm_location_lat_v1'), town.lat);
      expect(prefs.getDouble('farm_location_lng_v1'), town.lng);
      expect(prefs.getString('farm_location_place_en_v1'), isNull);
      expect(prefs.getString('farm_location_place_my_v1'), isNull);
    },
  );

  test('restoreProfile infers the region when only a town is known', () async {
    final (:container, prefs: _) = await _setUp({});
    final controller = container.read(farmLocationControllerProvider.notifier);

    await controller.restoreProfile(townId: 'taungoo');
    var state = container.read(farmLocationControllerProvider);
    expect(state.hasCompletedOnboarding, isTrue);
    expect(state.location.isGps, isFalse);
    expect(state.location.regionId, 'bago');
    expect(state.location.townId, 'taungoo');

    // A mismatched region still resolves through the town's real region.
    await controller.restoreProfile(regionId: 'mandalay', townId: 'taungoo');
    state = container.read(farmLocationControllerProvider);
    expect(state.location.regionId, 'bago');
    expect(state.location.townId, 'taungoo');
  });

  test('restoreProfile with only a region selects its first town', () async {
    final (:container, prefs: _) = await _setUp({});
    final controller = container.read(farmLocationControllerProvider.notifier);
    final mandalay = findRegionById('mandalay')!;

    await controller.restoreProfile(regionId: 'mandalay');

    final state = container.read(farmLocationControllerProvider);
    expect(state.hasCompletedOnboarding, isTrue);
    expect(state.location.isGps, isFalse);
    expect(state.location.regionId, 'mandalay');
    expect(state.location.townId, mandalay.towns.first.id);
  });

  test(
    'restoreProfile ignores invalid values without clearing location',
    () async {
      final (:container, :prefs) = await _setUp({});
      final controller = container.read(
        farmLocationControllerProvider.notifier,
      );
      await controller.selectRegionAndTown(regionId: 'bago', townId: 'taungoo');
      final before = container.read(farmLocationControllerProvider).location;

      // Out-of-range, non-finite and unknown inputs all leave the state intact.
      await controller.restoreProfile(
        isGps: true,
        latitude: 200,
        longitude: 96.4,
      );
      await controller.restoreProfile(
        isGps: true,
        latitude: double.nan,
        longitude: 96.4,
      );
      await controller.restoreProfile(
        isGps: true,
        latitude: 18.9,
        longitude: double.infinity,
      );
      await controller.restoreProfile(regionId: 'unknown', townId: 'unknown');
      await controller.restoreProfile();

      final after = container.read(farmLocationControllerProvider);
      expect(after.hasCompletedOnboarding, isTrue);
      expect(after.location.isGps, before.isGps);
      expect(after.location.lat, before.lat);
      expect(after.location.lng, before.lng);
      expect(after.location.regionId, before.regionId);
      expect(after.location.townId, before.townId);
      expect(prefs.getBool('farm_location_is_gps_v1'), isFalse);
      expect(prefs.getString('farm_location_region_id_v1'), 'bago');
      expect(prefs.getString('farm_location_town_id_v1'), 'taungoo');
    },
  );

  test('restoreProfile with an empty initial profile does nothing', () async {
    final (:container, :prefs) = await _setUp({});
    final controller = container.read(farmLocationControllerProvider.notifier);

    await controller.restoreProfile();

    final state = container.read(farmLocationControllerProvider);
    expect(state.hasCompletedOnboarding, isFalse);
    expect(prefs.getBool('farm_location_onboarding_done_v1'), isNull);
  });
}

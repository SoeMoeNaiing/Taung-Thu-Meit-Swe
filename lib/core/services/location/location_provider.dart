import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../i18n/locale_controller.dart';
import 'myanmar_locations.dart';

const String _kOnboardingDoneKey = 'farm_location_onboarding_done_v1';
const String _kRegionIdKey = 'farm_location_region_id_v1';
const String _kTownIdKey = 'farm_location_town_id_v1';
const String _kLatKey = 'farm_location_lat_v1';
const String _kLngKey = 'farm_location_lng_v1';
const String _kIsGpsKey = 'farm_location_is_gps_v1';

class FarmLocationState {
  const FarmLocationState({
    required this.location,
    required this.hasCompletedOnboarding,
  });

  final FarmLocation location;
  final bool hasCompletedOnboarding;

  FarmLocationState copyWith({
    FarmLocation? location,
    bool? hasCompletedOnboarding,
  }) {
    return FarmLocationState(
      location: location ?? this.location,
      hasCompletedOnboarding:
          hasCompletedOnboarding ?? this.hasCompletedOnboarding,
    );
  }
}

class FarmLocationController extends Notifier<FarmLocationState> {
  @override
  FarmLocationState build() {
    final prefs = ref.watch(sharedPreferencesProvider);
    final done = prefs.getBool(_kOnboardingDoneKey) ?? false;
    final regionId = prefs.getString(_kRegionIdKey);
    final townId = prefs.getString(_kTownIdKey);
    final isGps = prefs.getBool(_kIsGpsKey) ?? false;

    final region = regionById(regionId);
    final town = townById(region, townId);

    final lat = prefs.getDouble(_kLatKey) ?? town.lat;
    final lng = prefs.getDouble(_kLngKey) ?? town.lng;

    return FarmLocationState(
      location: FarmLocation(
        lat: lat,
        lng: lng,
        isGps: isGps,
        regionId: isGps ? null : region.id,
        townId: isGps ? null : town.id,
      ),
      hasCompletedOnboarding: done,
    );
  }

  Future<void> selectRegionAndTown({
    required String regionId,
    required String townId,
  }) async {
    final prefs = ref.read(sharedPreferencesProvider);
    final region = regionById(regionId);
    final town = townById(region, townId);

    await prefs.setString(_kRegionIdKey, region.id);
    await prefs.setString(_kTownIdKey, town.id);
    await prefs.setDouble(_kLatKey, town.lat);
    await prefs.setDouble(_kLngKey, town.lng);
    await prefs.setBool(_kIsGpsKey, false);
    await prefs.setBool(_kOnboardingDoneKey, true);

    state = FarmLocationState(
      location: FarmLocation(
        lat: town.lat,
        lng: town.lng,
        isGps: false,
        regionId: region.id,
        townId: town.id,
      ),
      hasCompletedOnboarding: true,
    );
  }

  Future<void> useGpsCoordinates({
    required double lat,
    required double lng,
  }) async {
    final prefs = ref.read(sharedPreferencesProvider);
    await prefs.setDouble(_kLatKey, lat);
    await prefs.setDouble(_kLngKey, lng);
    await prefs.setBool(_kIsGpsKey, true);
    await prefs.setBool(_kOnboardingDoneKey, true);

    state = FarmLocationState(
      location: FarmLocation(lat: lat, lng: lng, isGps: true),
      hasCompletedOnboarding: true,
    );
  }

  Future<void> markOnboardingCompleteWithoutChange() async {
    final prefs = ref.read(sharedPreferencesProvider);
    await prefs.setBool(_kOnboardingDoneKey, true);
    state = state.copyWith(hasCompletedOnboarding: true);
  }

  Future<void> reopenSetup() async {
    final prefs = ref.read(sharedPreferencesProvider);
    await prefs.setBool(_kOnboardingDoneKey, false);
    state = state.copyWith(hasCompletedOnboarding: false);
  }
}

final farmLocationControllerProvider =
    NotifierProvider<FarmLocationController, FarmLocationState>(
      FarmLocationController.new,
    );

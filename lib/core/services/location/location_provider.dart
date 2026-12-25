import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../i18n/locale_controller.dart';
import '../sync/sync_hooks.dart';
import 'location_resolver.dart';
import 'myanmar_locations.dart';

const String _kOnboardingDoneKey = 'farm_location_onboarding_done_v1';
const String _kRegionIdKey = 'farm_location_region_id_v1';
const String _kTownIdKey = 'farm_location_town_id_v1';
const String _kLatKey = 'farm_location_lat_v1';
const String _kLngKey = 'farm_location_lng_v1';
const String _kIsGpsKey = 'farm_location_is_gps_v1';
const String _kPlaceEnKey = 'farm_location_place_en_v1';
const String _kPlaceMyKey = 'farm_location_place_my_v1';

String? _composeResolvedPlace(String? town, String? region) {
  final t = town?.trim() ?? '';
  final r = region?.trim() ?? '';
  if (t.isEmpty && r.isEmpty) return null;
  if (t.isEmpty) return r;
  if (r.isEmpty || r == t) return t;
  return '$t • $r';
}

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
    final savedRegionId = prefs.getString(_kRegionIdKey);
    final savedTownId = prefs.getString(_kTownIdKey);
    final isGps = prefs.getBool(_kIsGpsKey) ?? false;

    final region = findRegionById(savedRegionId) ?? kMyanmarRegions.first;
    final town = townById(region, savedTownId);

    final lat = prefs.getDouble(_kLatKey) ?? town.lat;
    final lng = prefs.getDouble(_kLngKey) ?? town.lng;
    final placeEn = prefs.getString(_kPlaceEnKey);
    final placeMy = prefs.getString(_kPlaceMyKey);

    return FarmLocationState(
      location: FarmLocation(
        lat: lat,
        lng: lng,
        isGps: isGps,
        regionId: isGps ? savedRegionId : region.id,
        townId: isGps ? savedTownId : town.id,
        placeEn: isGps ? placeEn : null,
        placeMy: isGps ? placeMy : null,
      ),
      hasCompletedOnboarding: done,
    );
  }

  Future<void> selectRegionAndTown({
    required String regionId,
    required String townId,
    bool sync = true,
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
    await prefs.remove(_kPlaceEnKey);
    await prefs.remove(_kPlaceMyKey);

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
    if (sync) markProfileChanged(ref);
  }

  /// Saves a GPS point. When [place] is provided (hybrid offline/online
  /// resolution), the resolved town/region names are kept so weather tips,
  /// nearby shops and orders know which city or town this point is in.
  Future<void> useGpsCoordinates({
    required double lat,
    required double lng,
    ResolvedPlace? place,
    bool sync = true,
  }) async {
    final prefs = ref.read(sharedPreferencesProvider);
    await prefs.setDouble(_kLatKey, lat);
    await prefs.setDouble(_kLngKey, lng);
    await prefs.setBool(_kIsGpsKey, true);
    await prefs.setBool(_kOnboardingDoneKey, true);

    final regionId = place?.regionId;
    final townId = place?.townId;
    final placeEn = _composeResolvedPlace(place?.townEn, place?.regionEn);
    final placeMy = _composeResolvedPlace(place?.townMy, place?.regionMy);

    if (regionId != null && regionId.isNotEmpty) {
      await prefs.setString(_kRegionIdKey, regionId);
    } else {
      await prefs.remove(_kRegionIdKey);
    }
    if (townId != null && townId.isNotEmpty) {
      await prefs.setString(_kTownIdKey, townId);
    } else {
      await prefs.remove(_kTownIdKey);
    }
    if (placeEn != null) {
      await prefs.setString(_kPlaceEnKey, placeEn);
    } else {
      await prefs.remove(_kPlaceEnKey);
    }
    if (placeMy != null) {
      await prefs.setString(_kPlaceMyKey, placeMy);
    } else {
      await prefs.remove(_kPlaceMyKey);
    }

    state = FarmLocationState(
      location: FarmLocation(
        lat: lat,
        lng: lng,
        isGps: true,
        regionId: regionId,
        townId: townId,
        placeEn: placeEn,
        placeMy: placeMy,
      ),
      hasCompletedOnboarding: true,
    );
    if (sync) markProfileChanged(ref);
  }

  /// Applies farm location fields restored from the cloud profile.
  ///
  /// Invalid or empty values are ignored so a partial profile never clears a
  /// location already chosen on this phone.
  Future<void> restoreProfile({
    String? regionId,
    String? townId,
    bool isGps = false,
    double? latitude,
    double? longitude,
    String? placeEn,
    String? placeMy,
  }) async {
    final prefs = ref.read(sharedPreferencesProvider);

    bool validCoordinate(double? value, double limit) =>
        value != null && value.isFinite && value.abs() <= limit;

    if (isGps &&
        validCoordinate(latitude, 90) &&
        validCoordinate(longitude, 180)) {
      final lat = latitude!;
      final lng = longitude!;
      final nextRegionId = (regionId ?? '').trim();
      final nextTownId = (townId ?? '').trim();
      final nextPlaceEn = (placeEn ?? '').trim();
      final nextPlaceMy = (placeMy ?? '').trim();

      await prefs.setDouble(_kLatKey, lat);
      await prefs.setDouble(_kLngKey, lng);
      await prefs.setBool(_kIsGpsKey, true);
      await prefs.setBool(_kOnboardingDoneKey, true);

      if (nextRegionId.isNotEmpty) {
        await prefs.setString(_kRegionIdKey, nextRegionId);
      } else {
        await prefs.remove(_kRegionIdKey);
      }
      if (nextTownId.isNotEmpty) {
        await prefs.setString(_kTownIdKey, nextTownId);
      } else {
        await prefs.remove(_kTownIdKey);
      }
      if (nextPlaceEn.isNotEmpty) {
        await prefs.setString(_kPlaceEnKey, nextPlaceEn);
      } else {
        await prefs.remove(_kPlaceEnKey);
      }
      if (nextPlaceMy.isNotEmpty) {
        await prefs.setString(_kPlaceMyKey, nextPlaceMy);
      } else {
        await prefs.remove(_kPlaceMyKey);
      }

      state = FarmLocationState(
        location: FarmLocation(
          lat: lat,
          lng: lng,
          isGps: true,
          regionId: nextRegionId.isEmpty ? null : nextRegionId,
          townId: nextTownId.isEmpty ? null : nextTownId,
          placeEn: nextPlaceEn.isEmpty ? null : nextPlaceEn,
          placeMy: nextPlaceMy.isEmpty ? null : nextPlaceMy,
        ),
        hasCompletedOnboarding: true,
      );
      return;
    }

    final cleanedTownId = (townId ?? '').trim();
    final cleanedRegionId = (regionId ?? '').trim();
    final town = findTownById(cleanedTownId);
    final region =
        findRegionById(cleanedRegionId) ??
        findRegionForTown(town?.id) ??
        (town == null && cleanedTownId.isEmpty
            ? findRegionById(cleanedRegionId)
            : null);
    if (town != null && region != null) {
      final resolvedRegion = findRegionForTown(town.id) ?? region;
      await selectRegionAndTown(
        regionId: resolvedRegion.id,
        townId: town.id,
        sync: false,
      );
      return;
    }
    if (region != null && cleanedTownId.isEmpty) {
      await selectRegionAndTown(
        regionId: region.id,
        townId: region.towns.first.id,
        sync: false,
      );
    }
  }

  Future<void> markOnboardingCompleteWithoutChange({bool sync = true}) async {
    final prefs = ref.read(sharedPreferencesProvider);
    await prefs.setBool(_kOnboardingDoneKey, true);
    state = state.copyWith(hasCompletedOnboarding: true);
    if (sync) markProfileChanged(ref);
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

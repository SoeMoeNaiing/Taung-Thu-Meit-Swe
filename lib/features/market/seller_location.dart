import 'package:latlong2/latlong.dart';

import '../../core/services/location/location_provider.dart';
import '../../core/services/location/myanmar_locations.dart';

/// Valid uploader coordinates from a listing row, or null when absent/invalid.
LatLng? listingCoordinates(Map<String, dynamic> data) {
  final lat = data['latitude'];
  final lng = data['longitude'];
  if (lat is! num || lng is! num) return null;
  if (!lat.isFinite || !lng.isFinite) return null;
  if (lat.abs() > 90 || lng.abs() > 180) return null;
  return LatLng(lat.toDouble(), lng.toDouble());
}

/// Only coarse coordinates leave the device through the public listing.
Map<String, dynamic> listingLocation(FarmLocationState state) {
  if (!state.hasCompletedOnboarding) return {};
  final farm = state.location;
  if (!farm.isGps) {
    return farm.townId == null ? {} : {'town_id': farm.townId};
  }
  if (!farm.lat.isFinite ||
      !farm.lng.isFinite ||
      farm.lat.abs() > 90 ||
      farm.lng.abs() > 180) {
    return {};
  }
  return {
    'latitude': double.parse(farm.lat.toStringAsFixed(2)),
    'longitude': double.parse(farm.lng.toStringAsFixed(2)),
  };
}

String? locationLabel(Map<String, dynamic> data, {required bool myanmar}) {
  final lat = data['latitude'], lng = data['longitude'];
  if (lat is num && lng is num) {
    final prefix = myanmar ? 'အနီးစပ်ဆုံး GPS' : 'Approx. GPS';
    return '$prefix · ${lat.toStringAsFixed(2)}, ${lng.toStringAsFixed(2)}';
  }
  if (data['town_id'] != null) {
    for (final region in kMyanmarRegions) {
      for (final town in region.towns) {
        if (town.id == data['town_id']) {
          return myanmar
              ? '${town.nameMy}၊ ${region.nameMy}'
              : '${town.nameEn}, ${region.nameEn}';
        }
      }
    }
  }
  return null;
}

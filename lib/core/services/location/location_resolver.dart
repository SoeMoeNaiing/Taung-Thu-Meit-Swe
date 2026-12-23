import 'dart:convert';
import 'dart:math' as math;

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../i18n/locale_controller.dart';
import 'myanmar_locations.dart';

/// A GPS point resolved to a human place. Offline nearest-town matching works
/// without internet; an online reverse-geocoder refines places outside the
/// bundled gazetteer when a connection is available.
class ResolvedPlace {
  const ResolvedPlace({
    this.regionId,
    this.townId,
    this.regionEn,
    this.regionMy,
    this.townEn,
    this.townMy,
    this.distanceKm,
    this.source = 'offline',
  });

  final String? regionId;
  final String? townId;
  final String? regionEn;
  final String? regionMy;
  final String? townEn;
  final String? townMy;
  final double? distanceKm;
  final String source;

  bool get hasName =>
      (townEn ?? townMy ?? regionEn ?? regionMy ?? '').trim().isNotEmpty;

  ResolvedPlace copyWith({
    String? regionId,
    String? townId,
    String? regionEn,
    String? regionMy,
    String? townEn,
    String? townMy,
    double? distanceKm,
    String? source,
  }) {
    return ResolvedPlace(
      regionId: regionId ?? this.regionId,
      townId: townId ?? this.townId,
      regionEn: regionEn ?? this.regionEn,
      regionMy: regionMy ?? this.regionMy,
      townEn: townEn ?? this.townEn,
      townMy: townMy ?? this.townMy,
      distanceKm: distanceKm ?? this.distanceKm,
      source: source ?? this.source,
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
    'regionId': regionId,
    'townId': townId,
    'regionEn': regionEn,
    'regionMy': regionMy,
    'townEn': townEn,
    'townMy': townMy,
    'distanceKm': distanceKm,
    'source': source,
  };

  factory ResolvedPlace.fromJson(Map<String, dynamic> json) {
    return ResolvedPlace(
      regionId: json['regionId'] as String?,
      townId: json['townId'] as String?,
      regionEn: json['regionEn'] as String?,
      regionMy: json['regionMy'] as String?,
      townEn: json['townEn'] as String?,
      townMy: json['townMy'] as String?,
      distanceKm: (json['distanceKm'] as num?)?.toDouble(),
      source: (json['source'] as String?) ?? 'offline',
    );
  }

  factory ResolvedPlace.fromTown(
    TownOption town,
    RegionOption region,
    double distanceKm, {
    String source = 'offline',
  }) {
    return ResolvedPlace(
      regionId: region.id,
      townId: town.id,
      regionEn: region.nameEn,
      regionMy: region.nameMy,
      townEn: town.nameEn,
      townMy: town.nameMy,
      distanceKm: distanceKm,
      source: source,
    );
  }
}

/// Great-circle distance in kilometres between two coordinates.
double distanceKmBetween(double lat1, double lng1, double lat2, double lng2) {
  const earthRadiusKm = 6371.0088;
  double rad(double v) => v * math.pi / 180.0;
  final dLat = rad(lat2 - lat1);
  final dLng = rad(lng2 - lng1);
  final a =
      math.pow(math.sin(dLat / 2), 2) +
      math.cos(rad(lat1)) *
          math.cos(rad(lat2)) *
          math.pow(math.sin(dLng / 2), 2);
  return earthRadiusKm * 2 * math.atan2(math.sqrt(a), math.sqrt(1 - a));
}

const double kNearestTownRadiusKm = 80;

final RegExp _invisibleChars = RegExp(r'[\u200B-\u200D\uFEFF]');
final RegExp _latinPlaceSuffixes = RegExp(
  r'[\s,]+(township|town|city|district|region|state)$',
  caseSensitive: false,
);
final RegExp _myanmarPlaceSuffixes = RegExp(
  r'\s*(တိုင်းဒေသကြီး|ပြည်နယ်|မြို့နယ်|ခရိုင်|မြို့)$',
);

String _normalizedPlaceName(String value) {
  var normalized = value
      .replaceAll(_invisibleChars, '')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim()
      .toLowerCase();
  for (var i = 0; i < 2; i++) {
    final stripped = normalized
        .replaceFirst(_myanmarPlaceSuffixes, '')
        .replaceFirst(_latinPlaceSuffixes, '')
        .trim();
    if (stripped == normalized || stripped.isEmpty) break;
    normalized = stripped;
  }
  return normalized;
}

String _compactPlaceName(String value) =>
    _normalizedPlaceName(value)
        .replaceAll(RegExp(r'[^0-9a-z\u1000-\u10ff]'), '');

bool _samePlaceName(String a, String b) {
  final an = _normalizedPlaceName(a);
  final bn = _normalizedPlaceName(b);
  if (an.isEmpty || bn.isEmpty) return false;
  if (an == bn) return true;
  final ac = _compactPlaceName(a);
  final bc = _compactPlaceName(b);
  return ac.isNotEmpty && ac == bc;
}

/// Offline nearest-town lookup against the bundled Myanmar gazetteer.
ResolvedPlace offlinePlaceAt(
  double lat,
  double lng, {
  double maxKm = kNearestTownRadiusKm,
}) {
  TownOption? bestTown;
  RegionOption? bestRegion;
  var bestDistance = double.infinity;
  for (final region in kMyanmarRegions) {
    for (final town in region.towns) {
      final distance = distanceKmBetween(lat, lng, town.lat, town.lng);
      if (distance < bestDistance) {
        bestDistance = distance;
        bestTown = town;
        bestRegion = region;
      }
    }
  }
  if (bestTown == null || bestRegion == null || bestDistance > maxKm) {
    return ResolvedPlace(
      distanceKm: bestDistance.isFinite ? bestDistance : null,
      source: 'coordinates',
    );
  }
  return ResolvedPlace.fromTown(bestTown, bestRegion, bestDistance);
}

class LocationResolver {
  LocationResolver(
    this._prefs,
    this._dio, {
    this.timeout = const Duration(seconds: 4),
    this.reverseGeocodeUrl =
        'https://api.bigdatacloud.net/data/reverse-geocode-client',
  });

  final SharedPreferences _prefs;
  final Dio _dio;
  final Duration timeout;
  final String reverseGeocodeUrl;

  static const String _cachePrefix = 'farm_resolved_place_v1_';
  static const int _offlineRetryMs = 24 * 60 * 60 * 1000;

  Future<ResolvedPlace> resolve(double lat, double lng) async {
    final cacheKey = _cacheKey(lat, lng);
    final cached = _readCache(cacheKey);
    if (cached != null) {
      final savedAt = cached.savedAt;
      final age = savedAt is num
          ? DateTime.now().millisecondsSinceEpoch - savedAt.toInt()
          : _offlineRetryMs + 1;
      if (cached.place.source != 'coordinates' || age < _offlineRetryMs) {
        return cached.place;
      }
    }

    final offline = offlinePlaceAt(lat, lng);
    ResolvedPlace result = offline;
    try {
      final online = await _reverseOnline(lat, lng);
      if (online != null && online.hasName) {
        result = _mergeOnlineWithGazetteer(online, offline, lat, lng);
      }
    } catch (_) {
      // Offline matching or raw coordinates are always available.
    }
    await _writeCache(cacheKey, result);
    return result;
  }

  String _cacheKey(double lat, double lng) =>
      '$_cachePrefix${lat.toStringAsFixed(2)}_${lng.toStringAsFixed(2)}';

  _CachedPlace? _readCache(String key) {
    final raw = _prefs.getString(key);
    if (raw == null || raw.isEmpty) return null;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map<String, dynamic>) return null;
      final placeRaw = decoded['place'];
      if (placeRaw is! Map<String, dynamic>) return null;
      return _CachedPlace(
        ResolvedPlace.fromJson(placeRaw),
        savedAt: decoded['savedAt'],
      );
    } catch (_) {
      return null;
    }
  }

  Future<void> _writeCache(String key, ResolvedPlace place) async {
    try {
      await _prefs.setString(
        key,
        jsonEncode({
          'savedAt': DateTime.now().millisecondsSinceEpoch,
          'place': place.toJson(),
        }),
      );
    } catch (_) {
      // Cache failures should never block location setup.
    }
  }

  Future<ResolvedPlace?> _reverseOnline(double lat, double lng) async {
    final res = await _dio.get<Map<String, dynamic>>(
      reverseGeocodeUrl,
      queryParameters: {
        'latitude': lat,
        'longitude': lng,
        'localityLanguage': 'en',
      },
      options: Options(sendTimeout: timeout, receiveTimeout: timeout),
    );
    final data = res.data;
    if (data == null) return null;

    final candidates = <String>[];
    for (final key in const ['city', 'locality', 'principalSubdivision']) {
      final value = (data[key] as String?)?.trim() ?? '';
      if (value.isNotEmpty) candidates.add(value);
    }
    final info = data['localityInfo'];
    if (info is Map) {
      final admin = info['administrative'];
      if (admin is List) {
        for (final entry in admin) {
          if (entry is Map) {
            final name = (entry['name'] as String?)?.trim() ?? '';
            if (name.isNotEmpty) candidates.add(name);
          }
        }
      }
    }
    if (candidates.isEmpty) return null;

    final regionRaw = (data['principalSubdivision'] as String?)?.trim() ?? '';
    final townRaw = (data['city'] as String?)?.trim().isNotEmpty == true
        ? (data['city'] as String).trim()
        : (data['locality'] as String?)?.trim().isNotEmpty == true
        ? (data['locality'] as String).trim()
        : candidates.firstWhere(
            (c) => !_samePlaceName(c, regionRaw),
            orElse: () => candidates.first,
          );
    if (townRaw.isEmpty) return null;

    // Prefer our localized gazetteer names when the online result matches one
    // of the bundled Myanmar towns/regions.
    TownOption? matchedTown;
    RegionOption? matchedRegion;
    for (final region in kMyanmarRegions) {
      for (final town in region.towns) {
        if (candidates.any((c) => _samePlaceName(c, town.nameEn))) {
          matchedTown = town;
          matchedRegion = region;
          break;
        }
      }
      if (matchedTown != null) break;
    }
    if (matchedTown != null && matchedRegion != null) {
      return ResolvedPlace.fromTown(
        matchedTown,
        matchedRegion,
        offlinePlaceAt(lat, lng).distanceKm ?? 0,
        source: 'online',
      );
    }
    RegionOption? matchedRegionOnly;
    if (regionRaw.isNotEmpty) {
      for (final region in kMyanmarRegions) {
        if (_samePlaceName(regionRaw, region.nameEn)) {
          matchedRegionOnly = region;
          break;
        }
      }
    }
    final regionEn = matchedRegionOnly?.nameEn ?? regionRaw;
    final regionMy = matchedRegionOnly?.nameMy ?? regionRaw;
    return ResolvedPlace(
      regionId: matchedRegionOnly?.id,
      regionEn: regionEn.isEmpty ? null : regionEn,
      regionMy: regionMy.isEmpty ? null : regionMy,
      townEn: townRaw,
      townMy: townRaw,
      distanceKm: offlinePlaceAt(lat, lng).distanceKm,
      source: 'online',
    );
  }

  ResolvedPlace _mergeOnlineWithGazetteer(
    ResolvedPlace online,
    ResolvedPlace offline,
    double lat,
    double lng,
  ) {
    if (online.townId != null || online.regionId != null) {
      return online.copyWith(
        distanceKm: offline.distanceKm ?? online.distanceKm,
      );
    }
    // Keep the localized gazetteer names when the point is close to a known
    // town, otherwise show the online place name.
    if (offline.hasName && (offline.distanceKm ?? double.infinity) <= 15) {
      return offline.copyWith(source: 'online');
    }
    return online.copyWith(distanceKm: offline.distanceKm ?? online.distanceKm);
  }
}

class _CachedPlace {
  _CachedPlace(this.place, {this.savedAt});
  final ResolvedPlace place;
  final Object? savedAt;
}

final locationResolverProvider = Provider<LocationResolver>((ref) {
  return LocationResolver(ref.watch(sharedPreferencesProvider), Dio());
});

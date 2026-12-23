import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../models/weather_snapshot.dart';
import '../disease/disease_data_service.dart';
import '../location/location_provider.dart';
import '../location/location_resolver.dart';
import '../location/myanmar_locations.dart';
import '../weather/weather_provider.dart';
import 'shop_catalog.dart';

const int kDefaultNearbyShopLimit = 5;

final RegExp _invisibleChars = RegExp(r'[\u200B-\u200D\uFEFF]');
final RegExp _whitespaceRun = RegExp(r'\s+');
final RegExp _leadingNear = RegExp(r'^(near|အနီး)\s+', caseSensitive: false);
final RegExp _latinPlaceSuffix = RegExp(
  r'[\s,]+(township|town|city|district|region|state)$',
  caseSensitive: false,
);
// Burmese place words are written without spaces, so allow the suffix to be
// attached directly to the name (`တောင်ငူမြို့နယ်`, `ပဲခူးတိုင်းဒေသကြီး`).
final RegExp _myanmarPlaceSuffix = RegExp(
  r'\s*(တိုင်းဒေသကြီး|ပြည်နယ်|မြို့နယ်|ခရိုင်|မြို့)$',
);
final RegExp _placeSeparators = RegExp(r'[•,/|]');

/// A verified shop ranked for the farmer's current location/weather.
class NearbyShop {
  const NearbyShop({
    required this.shop,
    required this.products,
    required this.inStockCount,
    required this.score,
    this.distanceKm,
    this.placeMatchCount = 0,
    this.weatherRelevant = false,
  });

  final Shop shop;
  final List<Product> products;
  final int inStockCount;
  final double score;
  final double? distanceKm;
  final int placeMatchCount;
  final bool weatherRelevant;
}

/// Cleans a place label for matching: removes invisible format characters,
/// nearby markers, punctuation, and common administrative suffixes.
String normalizePlaceForMatch(String value) {
  var normalized = value
      .replaceAll(_invisibleChars, '')
      .replaceAll(_whitespaceRun, ' ')
      .trim()
      .toLowerCase()
      .replaceFirst(_leadingNear, '')
      .trim();
  for (var i = 0; i < 2; i++) {
    final stripped = normalized
        .replaceFirst(_myanmarPlaceSuffix, '')
        .replaceFirst(_latinPlaceSuffix, '')
        .trim();
    if (stripped == normalized || stripped.isEmpty) break;
    normalized = stripped;
  }
  return normalized;
}

List<String> _placeTokens(String? value) {
  if (value == null || value.trim().isEmpty) return const [];
  return value
      .split(_placeSeparators)
      .map(normalizePlaceForMatch)
      .where((token) => token.isNotEmpty)
      .toList(growable: false);
}

/// Place names associated with a farm location (town + region + any resolved
/// online names), normalized for matching.
List<String> locationPlaceTokens(FarmLocation loc) {
  final tokens = <String>{};
  void add(String? value) => tokens.addAll(_placeTokens(value));

  final town = findTownById(loc.townId);
  if (town != null) {
    add(town.nameEn);
    add(town.nameMy);
  }
  final region = findRegionById(loc.regionId) ?? findRegionForTown(loc.townId);
  if (region != null) {
    add(region.nameEn);
    add(region.nameMy);
  }
  add(loc.placeEn);
  add(loc.placeMy);
  return tokens.toList(growable: false);
}

/// Place names a shop is associated with (township/city/village/address).
List<String> shopPlaceTokens(Shop shop) {
  final tokens = <String>{};
  for (final value in [shop.township, shop.city, shop.village, shop.address]) {
    tokens.addAll(_placeTokens(value));
  }
  return tokens.toList(growable: false);
}

int _placeMatchCount(Shop shop, List<String> locationTokens) {
  if (locationTokens.isEmpty) return 0;
  final locationSet = locationTokens.toSet();
  final matches = <String>{};
  for (final token in shopPlaceTokens(shop)) {
    if (locationSet.contains(token)) matches.add(token);
  }
  return matches.length;
}

/// Great-circle distance from the farm to [shop], when the shop has
/// coordinates. Returns `null` for shops without a saved map pin.
double? nearbyShopDistanceKm(Shop shop, FarmLocation location) {
  final lat = shop.lat;
  final lng = shop.lng;
  if (lat == null || lng == null || !lat.isFinite || !lng.isFinite) {
    return null;
  }
  if (!location.lat.isFinite || !location.lng.isFinite) return null;
  return distanceKmBetween(location.lat, location.lng, lat, lng);
}

/// Whether [product] is especially relevant to the current weather (for
/// example fungicide when rain is likely, or fertilizer/soil care in heat).
bool isWeatherRelevantProduct(Product product, WeatherSnapshot? weather) {
  if (weather == null) return false;
  final text = '${product.category ?? ''} ${product.name}'
      .replaceAll(_invisibleChars, '')
      .toLowerCase();
  bool hasAny(List<String> needles) => needles.any(text.contains);

  final code = weather.weatherCode;
  final rainChance = weather.rainChancePercent ?? 0;
  final wet = code >= 51 || rainChance >= 60;
  final storm = code >= 95;
  final hot = weather.temperatureCelsius >= 34;

  if (storm || wet) {
    return hasAny(const [
      'မှို',
      'ပိုး',
      'fung',
      'pest',
      'insect',
      'disease',
      'bio',
    ]);
  }
  if (hot) {
    return hasAny(const [
      'ဓာတ်',
      'မြေဩဇာ',
      'fertil',
      'irrig',
      'water',
      'soil',
      'zinc',
      'potash',
    ]);
  }
  if (code <= 1) {
    return hasAny(const [
      'ပေါင်း',
      'herbic',
      'weed',
      'ဓာတ်',
      'မြေဩဇာ',
      'fertil',
    ]);
  }
  return hasAny(const [
    'ပေါင်း',
    'ပိုး',
    'မှို',
    'ဓာတ်',
    'မြေဩဇာ',
    'herbic',
    'pest',
    'fung',
    'fertil',
  ]);
}

/// Ranks verified shops for [location]. Place-name matches come first, then
/// map distance when both points have coordinates, a weather-relevant
/// category boost, and in-stock product count as a fallback signal.
List<NearbyShop> rankNearbyShops(
  ShopCatalog catalog,
  FarmLocation location, {
  WeatherSnapshot? weather,
  int limit = kDefaultNearbyShopLimit,
}) {
  if (limit <= 0) return const [];
  final locationTokens = locationPlaceTokens(location);
  final ranked = <NearbyShop>[];

  for (final shop in catalog.shops) {
    final status = (shop.status ?? '').trim().toLowerCase();
    if (status.isNotEmpty && status != 'verified') continue;

    final products = catalog.productsForShop(shop.id);
    final inStock = products
        .where((p) => p.isOrderable)
        .toList(growable: false);
    final placeMatches = _placeMatchCount(shop, locationTokens);
    final distanceKm = nearbyShopDistanceKm(shop, location);
    final weatherRelevant = inStock.any(
      (p) => isWeatherRelevantProduct(p, weather),
    );

    var score = 0.0;
    if (placeMatches > 0) {
      score += 40 + (placeMatches.clamp(1, 3) * 4);
    }
    if (distanceKm != null) {
      if (distanceKm <= 5) {
        score += 34;
      } else if (distanceKm <= 15) {
        score += 28;
      } else if (distanceKm <= 50) {
        score += 18;
      } else if (distanceKm <= 120) {
        score += 10;
      } else {
        score += 3;
      }
      score += 10 / (1 + distanceKm / 10);
    }
    if (weatherRelevant) score += 12;
    if (inStock.isNotEmpty) score += 6;
    score += inStock.length.clamp(0, 8).toDouble();

    ranked.add(
      NearbyShop(
        shop: shop,
        products: products,
        inStockCount: inStock.length,
        score: score,
        distanceKm: distanceKm,
        placeMatchCount: placeMatches,
        weatherRelevant: weatherRelevant,
      ),
    );
  }

  ranked.sort((a, b) {
    final byScore = b.score.compareTo(a.score);
    if (byScore != 0) return byScore;
    final byPlace = b.placeMatchCount.compareTo(a.placeMatchCount);
    if (byPlace != 0) return byPlace;
    final byDistance = (a.distanceKm ?? double.infinity).compareTo(
      b.distanceKm ?? double.infinity,
    );
    if (byDistance != 0) return byDistance;
    final byStock = b.inStockCount.compareTo(a.inStockCount);
    if (byStock != 0) return byStock;
    final byName = a.shop.name.compareTo(b.shop.name);
    if (byName != 0) return byName;
    return a.shop.id.compareTo(b.shop.id);
  });

  return ranked.take(limit).toList(growable: false);
}

/// Nearby shops react to the loaded catalog, current farm location and (when
/// available) current weather. Weather errors never block shop suggestions.
final nearbyShopsProvider = Provider<AsyncValue<List<NearbyShop>>>((ref) {
  final catalogAsync = ref.watch(shopCatalogProvider);
  final location = ref.watch(farmLocationControllerProvider).location;
  final weather = ref.watch(currentWeatherProvider).value;
  return catalogAsync.whenData(
    (catalog) => rankNearbyShops(
      catalog,
      location,
      weather: weather,
      limit: kDefaultNearbyShopLimit,
    ),
  );
});

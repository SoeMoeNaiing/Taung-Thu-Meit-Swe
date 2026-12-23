import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:taung_thu_meit_swe/core/i18n/locale_controller.dart';
import 'package:taung_thu_meit_swe/core/models/weather_snapshot.dart';
import 'package:taung_thu_meit_swe/core/services/disease/disease_data_service.dart';
import 'package:taung_thu_meit_swe/core/services/location/location_provider.dart';
import 'package:taung_thu_meit_swe/core/services/location/myanmar_locations.dart';
import 'package:taung_thu_meit_swe/core/services/shops/nearby_shops_service.dart';
import 'package:taung_thu_meit_swe/core/services/shops/shop_catalog.dart';
import 'package:taung_thu_meit_swe/core/services/weather/weather_provider.dart';

Product _product(
  String id, {
  String name = 'Item',
  String? category,
  String shopId = 's1',
  bool available = true,
  int? stock = 5,
  String? status,
  String? approval,
  double? price = 1000,
}) {
  return Product(
    id: id,
    name: name,
    category: category,
    shopId: shopId,
    available: available,
    stock: stock,
    status: status,
    approvalStatus: approval,
    price: price,
  );
}

Shop _shop(
  String id, {
  String? name,
  String? township,
  String? city,
  String? village,
  String? address,
  double? lat,
  double? lng,
  String? status = 'verified',
}) {
  return Shop(
    id: id,
    name: name ?? id,
    township: township,
    city: city,
    village: village,
    address: address,
    lat: lat,
    lng: lng,
    status: status,
  );
}

WeatherSnapshot _weather({double temp = 29, int code = 0, int? rain = 10}) {
  return WeatherSnapshot(
    temperatureCelsius: temp,
    weatherCode: code,
    fetchedAt: DateTime.utc(2026, 12, 23),
    rainChancePercent: rain,
  );
}

const _loc = FarmLocation(
  lat: 18.9430,
  lng: 96.4337,
  isGps: true,
  regionId: 'bago',
  townId: 'taungoo',
);

void main() {
  test('normalizes English/Burmese suffixes, nearby markers and zero-width characters', () {
    expect(normalizePlaceForMatch('  Taungoo Township '), 'taungoo');
    expect(normalizePlaceForMatch('Taungoo City'), 'taungoo');
    expect(normalizePlaceForMatch('Near Taungoo'), 'taungoo');
    expect(normalizePlaceForMatch('Shan State'), 'shan');
    expect(normalizePlaceForMatch('Yangon Region'), 'yangon');
    expect(normalizePlaceForMatch('တောင်ငူမြို့နယ်'), 'တောင်ငူ');
    expect(normalizePlaceForMatch('တောင်ငူ မြို့'), 'တောင်ငူ');
    expect(normalizePlaceForMatch('ပဲခူးတိုင်းဒေသကြီး'), 'ပဲခူး');
    expect(normalizePlaceForMatch('ချင်းပြည်နယ်'), 'ချင်း');
    expect(normalizePlaceForMatch('\u200Bတောင်\u200Cငူ\uFEFF'), 'တောင်ငူ');
    expect(normalizePlaceForMatch('   '), '');
    expect(normalizePlaceForMatch('မြို့'), 'မြို့');
  });

  test('extracts normalized place tokens from farm locations and shops', () {
    final locationTokens = locationPlaceTokens(_loc);
    expect(
      locationTokens,
      containsAll(['taungoo', 'တောင်ငူ', 'bago', 'ပဲခူး']),
    );

    const online = FarmLocation(
      lat: 21.3,
      lng: 92.9,
      isGps: true,
      placeEn: 'Hakha • Chin State',
      placeMy: 'ဟားခါး • ချင်းပြည်နယ်',
    );
    expect(
      locationPlaceTokens(online),
      containsAll(['hakha', 'chin', 'ဟားခါး', 'ချင်း']),
    );

    final tokens = shopPlaceTokens(
      _shop(
        's1',
        township: 'Taungoo Township',
        city: '\u200Bတောင်ငူ\u200Cမြို့နယ်',
        village: 'Near Taungoo',
        address: 'Main Rd, Pyay',
      ),
    );
    expect(tokens, containsAll(['taungoo', 'တောင်ငူ', 'pyay']));
    expect(tokens, isNot(contains('')));
  });

  test('computes shop distance only when coordinates exist', () {
    expect(nearbyShopDistanceKm(_shop('none'), _loc), isNull);
    expect(nearbyShopDistanceKm(_shop('lat', lat: 18.9), _loc), isNull);
    expect(
      nearbyShopDistanceKm(_shop('here', lat: _loc.lat, lng: _loc.lng), _loc),
      closeTo(0, 0.001),
    );
    final mandalay = nearbyShopDistanceKm(
      _shop('mandalay', lat: 21.9588, lng: 96.0891),
      _loc,
    );
    expect(mandalay, inInclusiveRange(320, 360));
    expect(
      nearbyShopDistanceKm(_shop('nan', lat: double.nan, lng: 96.43), _loc),
      isNull,
    );
  });

  test('weather relevance follows storm/rain, heat and clear conditions', () {
    final rain = _weather(code: 61);
    final storm = _weather(code: 95);
    final wetByChance = _weather(code: 0, rain: 70);
    final hot = _weather(temp: 35, code: 1);
    final clear = _weather(temp: 29, code: 0, rain: 10);
    final cloudy = _weather(temp: 29, code: 3);

    final fungicide = _product('p', name: 'Fungicide', category: 'မှိုသတ်ဆေး');
    final herbicide = _product(
      'p',
      name: 'Weed killer',
      category: 'ပေါင်းသတ်ဆေး',
    );
    final fertilizer = _product(
      'p',
      name: 'Urea',
      category: 'င\u200cဓာတ်မြေဩဇာ',
    );
    final seed = _product('p', name: 'Rice seed', category: 'မျိုးစေ့');
    final namedFungicide = _product(
      'p',
      name: 'Fungicide',
      category: 'မျိုးစေ့',
    );

    expect(isWeatherRelevantProduct(fungicide, null), isFalse);
    expect(isWeatherRelevantProduct(fungicide, rain), isTrue);
    expect(isWeatherRelevantProduct(fungicide, storm), isTrue);
    expect(isWeatherRelevantProduct(fungicide, wetByChance), isTrue);
    expect(isWeatherRelevantProduct(herbicide, rain), isFalse);
    expect(isWeatherRelevantProduct(namedFungicide, rain), isTrue);

    expect(isWeatherRelevantProduct(fertilizer, hot), isTrue);
    expect(isWeatherRelevantProduct(herbicide, hot), isFalse);

    expect(isWeatherRelevantProduct(herbicide, clear), isTrue);
    expect(isWeatherRelevantProduct(fertilizer, clear), isTrue);
    expect(isWeatherRelevantProduct(fungicide, clear), isFalse);

    expect(isWeatherRelevantProduct(fungicide, cloudy), isTrue);
    expect(isWeatherRelevantProduct(herbicide, cloudy), isTrue);
    expect(isWeatherRelevantProduct(seed, cloudy), isFalse);
  });

  test(
    'ranking excludes unverified shops and uses deterministic tie-breakers',
    () {
      final catalog = ShopCatalog(
        products: [
          _product('p1', shopId: 'a'),
          _product('p2', shopId: 'b'),
          _product('p3', shopId: 'c'),
          _product('p4', shopId: 'd'),
        ],
        shops: [
          _shop('a', name: 'Verified A'),
          _shop('b', name: 'Empty status B', status: ''),
          _shop('c', name: 'Pending C', status: 'pending'),
          _shop('d', name: 'Verified D', status: 'Verified'),
        ],
      );
      final ranked = rankNearbyShops(catalog, _loc);
      expect(ranked.map((r) => r.shop.id).toList(), ['b', 'a', 'd']);
    },
  );

  test('place-name match outranks a far shop with more stock', () {
    final catalog = ShopCatalog(
      products: [
        _product('a1', shopId: 'taungoo', category: 'မျိုးစေ့'),
        for (var i = 0; i < 5; i++)
          _product(
            'b$i',
            name: 'Extra $i',
            shopId: 'other',
            category: 'မျိုးစေ့',
          ),
      ],
      shops: [
        _shop('taungoo', name: 'Taungoo Agro', township: 'တောင်ငူမြို့နယ်'),
        _shop(
          'other',
          name: 'Many Stock',
          township: 'Yangon',
          lat: 16.8,
          lng: 96.15,
        ),
      ],
    );
    final ranked = rankNearbyShops(catalog, _loc, weather: _weather());
    expect(ranked.first.shop.id, 'taungoo');
    expect(ranked.first.placeMatchCount, greaterThan(0));
    expect(ranked.last.placeMatchCount, 0);
    expect(ranked.last.inStockCount, 5);
  });

  test('ranks by map distance and pushes shops without coordinates later', () {
    final catalog = ShopCatalog(
      products: [
        for (final id in ['near', 'far', 'nop']) _product('p-$id', shopId: id),
      ],
      shops: [
        _shop('near', name: 'Near', lat: 18.95, lng: 96.44),
        _shop('far', name: 'Far', lat: 19.3, lng: 96.43),
        _shop('nop', name: 'No pin'),
      ],
    );
    final ranked = rankNearbyShops(catalog, _loc);
    expect(ranked.map((r) => r.shop.id).toList(), ['near', 'far', 'nop']);
    expect(ranked[0].distanceKm, lessThan(5));
    expect(ranked[1].distanceKm, inInclusiveRange(30, 50));
    expect(ranked[0].distanceKm!, lessThan(ranked[1].distanceKm!));
    expect(ranked[2].distanceKm, isNull);
  });

  test('weather-relevant products boost otherwise tied shops', () {
    final rainCatalog = ShopCatalog(
      products: [
        _product(
          'fung',
          name: 'Fungicide',
          category: 'မှိုသတ်ဆေး',
          shopId: 'chem',
        ),
        _product('seed', name: 'Seeds', category: 'မျိုးစေ့', shopId: 'seeds'),
      ],
      shops: [
        _shop('chem', name: 'Z Chem'),
        _shop('seeds', name: 'A Seeds'),
      ],
    );
    final rainy = rankNearbyShops(
      rainCatalog,
      _loc,
      weather: _weather(code: 61),
    );
    expect(rainy.first.shop.id, 'chem');
    expect(rainy.first.weatherRelevant, isTrue);
    expect(rainy.last.weatherRelevant, isFalse);

    final clear = rankNearbyShops(rainCatalog, _loc, weather: _weather());
    expect(clear.first.shop.id, 'seeds');
    expect(clear.every((r) => !r.weatherRelevant), isTrue);

    final hotCatalog = ShopCatalog(
      products: [
        _product('fert', name: 'Urea', category: 'ဓာတ်မြေဩဇာ', shopId: 'fert'),
        _product('seed', name: 'Seeds', category: 'မျိုးစေ့', shopId: 'seed'),
      ],
      shops: [
        _shop('fert', name: 'Z Fert'),
        _shop('seed', name: 'A Seed'),
      ],
    );
    final hot = rankNearbyShops(
      hotCatalog,
      _loc,
      weather: _weather(temp: 35, code: 1, rain: 0),
    );
    expect(hot.first.shop.id, 'fert');
    expect(hot.first.weatherRelevant, isTrue);
  });

  test('falls back to orderable in-stock product count and honors limit', () {
    final catalog = ShopCatalog(
      products: [
        _product('a1', shopId: 'a'),
        _product('a2', shopId: 'a'),
        _product('b1', shopId: 'b'),
        _product('b2', shopId: 'b', stock: 0),
        _product('b3', shopId: 'b', available: false),
        _product('b4', shopId: 'b', status: 'inactive'),
        _product('b5', shopId: 'b', approval: 'pending'),
      ],
      shops: [
        _shop('a', name: 'Z Shop'),
        _shop('b', name: 'A Shop'),
      ],
    );
    final ranked = rankNearbyShops(catalog, _loc);
    expect(ranked.first.shop.id, 'a');
    expect(ranked.first.inStockCount, 2);
    expect(ranked.first.products, hasLength(2));
    expect(ranked.last.shop.id, 'b');
    expect(ranked.last.inStockCount, 1);
    expect(ranked.last.products, hasLength(5));

    final many = ShopCatalog(
      products: [for (var i = 0; i < 7; i++) _product('p$i', shopId: 's$i')],
      shops: [for (var i = 0; i < 7; i++) _shop('s$i', name: 'Shop $i')],
    );
    expect(rankNearbyShops(many, _loc), hasLength(5));
    expect(rankNearbyShops(many, _loc, limit: 2), hasLength(2));
    expect(rankNearbyShops(many, _loc, limit: 10), hasLength(7));
    expect(rankNearbyShops(many, _loc, limit: 0), isEmpty);
  });

  test('nearbyShopsProvider follows catalog and location updates even when weather fails', () async {
    SharedPreferences.setMockInitialValues({
      'farm_location_onboarding_done_v1': true,
      'farm_location_region_id_v1': 'bago',
      'farm_location_town_id_v1': 'taungoo',
    });
    final prefs = await SharedPreferences.getInstance();
    final catalog = ShopCatalog(
      products: [
        _product(
          'p-taungoo',
          name: 'Taungoo Seed',
          category: 'မျိုးစေ့',
          shopId: 's-taungoo',
        ),
        _product(
          'p-mandalay',
          name: 'Mandalay Fertilizer',
          category: 'ဓာတ်မြေဩဇာ',
          shopId: 's-mandalay',
        ),
      ],
      shops: [
        _shop('s-taungoo', name: 'Taungoo Agro', township: 'Taungoo'),
        _shop(
          's-mandalay',
          name: 'Mandalay Agro',
          township: 'Mandalay',
          lat: 21.9588,
          lng: 96.0891,
        ),
      ],
    );
    final container = ProviderContainer(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        shopCatalogProvider.overrideWith((ref) async => catalog),
        currentWeatherProvider.overrideWith(
          (ref) async => throw StateError('weather offline'),
        ),
      ],
    );
    addTearDown(container.dispose);
    final sub = container.listen(nearbyShopsProvider, (_, _) {});
    addTearDown(sub.close);

    expect(
      container.read(nearbyShopsProvider),
      isA<AsyncLoading<List<NearbyShop>>>(),
    );
    await container.read(shopCatalogProvider.future);
    await expectLater(
      container.read(currentWeatherProvider.future),
      throwsStateError,
    );
    await Future<void>.delayed(Duration.zero);

    final value = container.read(nearbyShopsProvider);
    expect(value, isA<AsyncData<List<NearbyShop>>>());
    final shops = value.value!;
    expect(shops.first.shop.id, 's-taungoo');
    expect(shops.map((s) => s.shop.id), contains('s-mandalay'));

    await container
        .read(farmLocationControllerProvider.notifier)
        .selectRegionAndTown(regionId: 'mandalay', townId: 'mandalay_city');
    final mandalay = container.read(nearbyShopsProvider).value!;
    expect(mandalay.first.shop.id, 's-mandalay');
  });

  test(
    'nearbyShopsProvider applies weather boost when weather is available',
    () async {
      SharedPreferences.setMockInitialValues({
        'farm_location_onboarding_done_v1': true,
        'farm_location_region_id_v1': 'bago',
        'farm_location_town_id_v1': 'taungoo',
      });
      final prefs = await SharedPreferences.getInstance();
      final catalog = ShopCatalog(
        products: [
          _product(
            'fung',
            name: 'Fungicide',
            category: 'မှိုသတ်ဆေး',
            shopId: 'chem',
          ),
          _product(
            'seed',
            name: 'Seeds',
            category: 'မျိုးစေ့',
            shopId: 'seeds',
          ),
        ],
        shops: [
          _shop('chem', name: 'Z Chem'),
          _shop('seeds', name: 'A Seeds'),
        ],
      );
      final container = ProviderContainer(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          shopCatalogProvider.overrideWith((ref) async => catalog),
          currentWeatherProvider.overrideWith(
            (ref) async => _weather(code: 61),
          ),
        ],
      );
      addTearDown(container.dispose);
      final sub = container.listen(nearbyShopsProvider, (_, _) {});
      addTearDown(sub.close);

      await container.read(shopCatalogProvider.future);
      await container.read(currentWeatherProvider.future);
      await Future<void>.delayed(Duration.zero);

      final shops = container.read(nearbyShopsProvider).value!;
      expect(shops.first.shop.id, 'chem');
      expect(shops.first.weatherRelevant, isTrue);
    },
  );
}

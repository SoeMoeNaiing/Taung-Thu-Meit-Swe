import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'disease_data_service.dart';

/// Always fetches every shop + every product from the DB.
/// Groups products under their shop via products.shopId → shops.$id.
/// Does NOT filter by location, disease, availability, or anything else.
final allShopGroupsProvider = FutureProvider<List<(Shop, List<Product>)>>((
  ref,
) async {
  final data = ref.watch(diseaseDataServiceProvider);

  final results = await Future.wait([
    data.fetchAllShops(),
    data.fetchAllProducts(),
  ]);
  final shops = results[0] as List<Shop>;
  final products = results[1] as List<Product>;

  final grouped = <String, List<Product>>{};
  for (final p in products) {
    final sid = p.shopId;
    if (sid != null && sid.isNotEmpty) {
      grouped.putIfAbsent(sid, () => []).add(p);
    }
  }

  final entries = <(Shop, List<Product>)>[];
  for (final shop in shops) {
    entries.add((shop, grouped[shop.id] ?? const <Product>[]));
  }
  return entries;
});

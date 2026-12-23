import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../disease/disease_data_service.dart';

class ShopCatalog {
  const ShopCatalog({required this.products, required this.shops});

  final List<Product> products;
  final List<Shop> shops;

  Map<String, Shop> get shopById => {for (final s in shops) s.id: s};

  List<Product> productsForShop(String shopId) =>
      products.where((p) => p.shopId == shopId).toList(growable: false);

  List<String> get categories {
    final values = <String>{
      for (final p in products)
        if ((p.category ?? '').trim().isNotEmpty) p.category!.trim(),
    }.toList()..sort();
    return values;
  }

  List<String> get areas {
    final values = <String>{
      for (final s in shops)
        for (final place in [s.township, s.city])
          if ((place ?? '').trim().isNotEmpty) place!.trim(),
    }.toList()..sort();
    return values;
  }
}

/// Index-backed catalog: only active products and verified shops are loaded.
final shopCatalogProvider = FutureProvider<ShopCatalog>((ref) async {
  final service = ref.watch(diseaseDataServiceProvider);
  final results = await Future.wait([
    service.loadActiveProducts(),
    service.loadVerifiedShops(),
  ]);
  return ShopCatalog(
    products: results[0] as List<Product>,
    shops: results[1] as List<Shop>,
  );
});

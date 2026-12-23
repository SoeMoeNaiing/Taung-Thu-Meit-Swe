import 'package:appwrite/appwrite.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../config/appwrite_config.dart';
import '../disease/disease_data_service.dart';
import '../location/myanmar_locations.dart';
import '../sync/sync_provider.dart';

class OrderRow {
  final String id;
  final String orderId;
  final String ownerUserId;
  final String shopId;
  final String itemId;
  final int quantity;
  final int totalMmk;
  final String status;
  final String? createdAt;
  final String? farmerPhone;
  final String? regionId;
  final String? townId;

  const OrderRow({
    required this.id,
    required this.orderId,
    required this.ownerUserId,
    required this.shopId,
    required this.itemId,
    required this.quantity,
    required this.totalMmk,
    required this.status,
    this.createdAt,
    this.farmerPhone,
    this.regionId,
    this.townId,
  });

  factory OrderRow.fromRow(Map<String, dynamic> d, String rowId) {
    return OrderRow(
      id: rowId,
      orderId: (d['order_id'] as String?) ?? '',
      ownerUserId: (d['owner_user_id'] as String?) ?? '',
      shopId: (d['shop_id'] as String?) ?? '',
      itemId: (d['item_id'] as String?) ?? '',
      quantity: (d['quantity'] as num?)?.toInt() ?? 0,
      totalMmk: (d['total_mmk'] as num?)?.toInt() ?? 0,
      status: (d['status'] as String?) ?? '',
      createdAt: d['created_at'] as String?,
      farmerPhone: d['farmer_phone'] as String?,
      regionId: d['region_id'] as String?,
      townId: d['town_id'] as String?,
    );
  }
}

class ShopOrderRepository {
  ShopOrderRepository(this._tables);
  final TablesDB _tables;

  Future<String> placeOrder({
    required String userId,
    required Shop shop,
    required Product product,
    FarmLocation? location,
    String? farmerPhone,
    int quantity = 1,
  }) async {
    final now = DateTime.now().toUtc();
    final orderId =
        'ORD-${now.millisecondsSinceEpoch}-${userId.hashCode.abs() % 1000}';
    final total = ((product.price ?? 0) * quantity).round();

    final row = await _tables.createRow(
      databaseId: AppwriteConfig.databaseId,
      tableId: AppwriteConfig.shopOrdersCollectionId,
      rowId: ID.unique(),
      data: {
        'order_id': orderId,
        'owner_user_id': userId,
        'shop_id': shop.id,
        'item_id': product.id,
        'quantity': quantity,
        'total_mmk': total,
        'status': 'pending',
        'created_at': now.toIso8601String(),
        'farmer_phone': farmerPhone ?? '',
        'region_id': location?.regionId ?? '',
        'town_id': location?.townId ?? '',
      },
    );
    return row.$id;
  }

  Future<List<OrderRow>> listForUser(String userId, {int limit = 50}) async {
    final res = await _tables.listRows(
      databaseId: AppwriteConfig.databaseId,
      tableId: AppwriteConfig.shopOrdersCollectionId,
      queries: [
        Query.equal('owner_user_id', [userId]),
        Query.orderDesc('created_at'),
        Query.limit(limit),
      ],
    );
    return res.rows.map((r) => OrderRow.fromRow(r.data, r.$id)).toList();
  }

  Future<List<OrderRow>> listForUserAtShop(String userId, String shopId) async {
    final res = await _tables.listRows(
      databaseId: AppwriteConfig.databaseId,
      tableId: AppwriteConfig.shopOrdersCollectionId,
      queries: [
        Query.equal('owner_user_id', [userId]),
        Query.equal('shop_id', [shopId]),
        Query.orderDesc('created_at'),
        Query.limit(20),
      ],
    );
    return res.rows.map((r) => OrderRow.fromRow(r.data, r.$id)).toList();
  }
}

final shopOrderRepositoryProvider = Provider<ShopOrderRepository>((ref) {
  return ShopOrderRepository(ref.watch(appwriteTablesDbProvider));
});

import 'package:appwrite/appwrite.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../config/appwrite_config.dart';
import '../disease/disease_data_service.dart';
import 'farmer_phone.dart';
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

  bool get hasFarmerPhone => (farmerPhone ?? '').trim().isNotEmpty;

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

class OrderException implements Exception {
  const OrderException(this.code, this.message);
  final String code;
  final String message;

  @override
  String toString() => message;
}

/// Receipt returned from a committed shop order.
class PlacedOrder {
  const PlacedOrder({
    required this.rowId,
    required this.orderId,
    required this.quantity,
    required this.totalMmk,
    required this.unitPrice,
  });

  final String rowId;
  final String orderId;
  final int quantity;
  final int totalMmk;
  final double unitPrice;
}

class ShopOrderRepository {
  ShopOrderRepository(this._tables);
  final TablesDB _tables;

  /// Backwards-compatible helper returning the created order row id.
  Future<String> placeOrder({
    required String userId,
    required Shop shop,
    required Product product,
    FarmLocation? location,
    required String farmerPhone,
    int quantity = 1,
  }) async {
    final placed = await placeOrderReceipt(
      userId: userId,
      shop: shop,
      product: product,
      location: location,
      farmerPhone: farmerPhone,
      quantity: quantity,
    );
    return placed.rowId;
  }

  /// Places an order atomically:
  /// read product inside the transaction → validate stock & status →
  /// decrement stock → insert `shop_orders` row → commit. Any failure rolls
  /// the whole transaction back so stock and orders never drift apart.
  Future<PlacedOrder> placeOrderReceipt({
    required String userId,
    required Shop shop,
    required Product product,
    FarmLocation? location,
    required String farmerPhone,
    int quantity = 1,
  }) async {
    final uid = userId.trim();
    if (uid.isEmpty) {
      throw const OrderException(
        'missing_user',
        'Your farmer profile is not ready yet.',
      );
    }
    if (quantity < 1) {
      throw const OrderException(
        'invalid_quantity',
        'Quantity must be at least 1.',
      );
    }
    final phone = normalizeFarmerPhone(farmerPhone);
    if (phone == null) {
      throw const OrderException(
        'missing_phone',
        'A valid phone number is required so the shop can confirm your order.',
      );
    }

    final transaction = await _tables.createTransaction();
    try {
      final current = await _tables.getRow(
        databaseId: AppwriteConfig.databaseId,
        tableId: kProductsTableId,
        rowId: product.id,
        transactionId: transaction.$id,
      );
      final data = current.data;
      final status = (data['status'] as String?)?.trim();
      final approval = (data['approvalStatus'] as String?)?.trim();
      final available = data['available'] == true;
      final liveStock = (data['stock'] as num?)?.toInt();
      final livePrice = (data['price'] as num?)?.toDouble();
      final liveShopId = (data['shopId'] as String?)?.trim();

      if ((status != null && status.isNotEmpty && status != 'active') ||
          (approval != null && approval.isNotEmpty && approval != 'approved')) {
        throw const OrderException(
          'unavailable',
          'This product is no longer available.',
        );
      }
      if (!available) {
        throw const OrderException(
          'unavailable',
          'This product is currently unavailable.',
        );
      }
      if (liveShopId != null &&
          liveShopId.isNotEmpty &&
          liveShopId != shop.id) {
        throw const OrderException(
          'shop_changed',
          'This product now belongs to a different shop. Refresh and retry.',
        );
      }
      if (liveStock == null || liveStock < quantity) {
        throw OrderException(
          'out_of_stock',
          liveStock == null || liveStock <= 0
              ? 'This product is out of stock.'
              : 'Only $liveStock left in stock.',
        );
      }
      final unitPrice = livePrice ?? product.price;
      if (unitPrice == null || unitPrice < 0) {
        throw const OrderException(
          'invalid_price',
          'This product has no valid price yet.',
        );
      }

      final remaining = liveStock - quantity;
      final now = DateTime.now().toUtc();
      final orderId =
          'ORD-${now.millisecondsSinceEpoch}-${uid.hashCode.abs() % 1000}';
      final total = (unitPrice * quantity).round();

      await _tables.updateRow(
        databaseId: AppwriteConfig.databaseId,
        tableId: kProductsTableId,
        rowId: product.id,
        data: {'stock': remaining},
        transactionId: transaction.$id,
      );

      final row = await _tables.createRow(
        databaseId: AppwriteConfig.databaseId,
        tableId: AppwriteConfig.shopOrdersCollectionId,
        rowId: ID.unique(),
        transactionId: transaction.$id,
        data: {
          'order_id': orderId,
          'owner_user_id': uid,
          'shop_id': shop.id,
          'item_id': product.id,
          'quantity': quantity,
          'total_mmk': total,
          'status': 'pending',
          'created_at': now.toIso8601String(),
          'farmer_phone': phone,
          'region_id': location?.regionId ?? '',
          'town_id': location?.townId ?? '',
        },
      );

      await _tables.updateTransaction(
        transactionId: transaction.$id,
        commit: true,
      );
      return PlacedOrder(
        rowId: row.$id,
        orderId: orderId,
        quantity: quantity,
        totalMmk: total,
        unitPrice: unitPrice,
      );
    } catch (error) {
      try {
        await _tables.updateTransaction(
          transactionId: transaction.$id,
          rollback: true,
        );
      } catch (_) {
        // The transaction may already have expired or rolled back.
      }
      rethrow;
    }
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

import 'package:appwrite/appwrite.dart';
import 'package:appwrite/models.dart' as models;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../config/appwrite_config.dart';
import '../../i18n/shared_preferences_provider.dart';
import '../auth/auth_providers.dart';
import '../disease/disease_data_service.dart';
import '../location/myanmar_locations.dart';
import '../sync/offline_sync_status.dart';
import '../sync/sync_hooks.dart';
import 'farmer_phone.dart';
import 'shop_order_local_store.dart';
import 'shop_order_rate_guard.dart';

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
  final bool queued;

  bool get hasFarmerPhone => (farmerPhone ?? '').trim().isNotEmpty;

  bool get isCancelledStatus {
    final normalized = status.trim().toLowerCase();
    return normalized == 'cancelled' ||
        normalized == 'canceled' ||
        normalized == 'rejected';
  }

  /// Pending online orders and queued offline orders can be cancelled;
  /// confirmed, completed, and already-cancelled orders cannot.
  bool get canCancel {
    final normalized = status.trim().toLowerCase();
    return normalized.isEmpty || normalized == 'pending';
  }

  OrderRow copyWith({
    String? id,
    String? orderId,
    String? ownerUserId,
    String? shopId,
    String? itemId,
    int? quantity,
    int? totalMmk,
    String? status,
    String? createdAt,
    String? farmerPhone,
    String? regionId,
    String? townId,
    bool? queued,
  }) {
    return OrderRow(
      id: id ?? this.id,
      orderId: orderId ?? this.orderId,
      ownerUserId: ownerUserId ?? this.ownerUserId,
      shopId: shopId ?? this.shopId,
      itemId: itemId ?? this.itemId,
      quantity: quantity ?? this.quantity,
      totalMmk: totalMmk ?? this.totalMmk,
      status: status ?? this.status,
      createdAt: createdAt ?? this.createdAt,
      farmerPhone: farmerPhone ?? this.farmerPhone,
      regionId: regionId ?? this.regionId,
      townId: townId ?? this.townId,
      queued: queued ?? this.queued,
    );
  }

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
    this.queued = false,
  });

  factory OrderRow.fromRow(
    Map<String, dynamic> d,
    String rowId, {
    bool queued = false,
  }) {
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
      queued: queued,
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

/// One cursor page of shop orders ordered newest first.
class OrderPage {
  const OrderPage({required this.rows, required this.hasMore, this.nextCursor});

  final List<OrderRow> rows;
  final bool hasMore;
  final String? nextCursor;
}

/// Receipt returned from a committed shop order.
class PlacedOrder {
  const PlacedOrder({
    required this.rowId,
    required this.orderId,
    required this.quantity,
    required this.totalMmk,
    required this.unitPrice,
    this.queued = false,
  });

  final String rowId;
  final String orderId;
  final int quantity;
  final int totalMmk;
  final double unitPrice;
  final bool queued;
}

class ShopOrderRepository {
  factory ShopOrderRepository(
    TablesDB tables, {
    ShopOrderLocalStore? localStore,
    ShopOrderRateGuard? rateGuard,
    void Function()? onLocalChange,
    void Function()? onSyncRequested,
  }) {
    final guard =
        rateGuard ??
        (localStore == null
            ? null
            : ShopOrderRateGuard(prefs: localStore.prefs));
    return ShopOrderRepository._(
      tables,
      localStore,
      guard,
      onLocalChange,
      onSyncRequested,
    );
  }

  ShopOrderRepository._(
    this._tables,
    this._localStore,
    this._rateGuard,
    this._onLocalChange,
    this._onSyncRequested,
  );

  final TablesDB _tables;
  final ShopOrderLocalStore? _localStore;
  final ShopOrderRateGuard? _rateGuard;
  final void Function()? _onLocalChange;
  final void Function()? _onSyncRequested;

  void _notifyLocalChange() {
    try {
      _onLocalChange?.call();
    } catch (_) {}
  }

  void _requestSync() {
    try {
      _onSyncRequested?.call();
    } catch (_) {}
  }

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
  ///
  /// When a [ShopOrderLocalStore] is attached and the network is unavailable,
  /// the order is queued locally with a deterministic row/order id and synced
  /// automatically once connectivity returns.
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

    final guard = _rateGuard;
    if (guard != null) {
      final decision = await guard.reserve(uid);
      if (!decision.allowed) {
        throw OrderException(
          'rate_limited',
          decision.scope == 'hour'
              ? 'You have reached the hourly order limit. Please try again later.'
              : 'Too many orders in a short time. Please wait a moment and try again.',
        );
      }
    }

    final now = DateTime.now().toUtc();
    final attempt = ID.unique();
    final rowId = deterministicRowId('shop_order', '$uid|$attempt');
    final orderId =
        'ORD-${now.millisecondsSinceEpoch}-${rowId.substring(0, 8)}';
    final createdAt = now.toIso8601String();
    final regionId = location?.regionId ?? '';
    final townId = location?.townId ?? '';
    final store = _localStore;
    final localPrice = product.price;

    try {
      final placed = await _commitOrder(
        uid: uid,
        shopId: shop.id,
        productId: product.id,
        quantity: quantity,
        rowId: rowId,
        orderId: orderId,
        farmerPhone: phone,
        regionId: regionId,
        townId: townId,
        createdAt: createdAt,
        fallbackUnitPrice: localPrice,
      );
      if (store != null) {
        final savedRow = OrderRow(
          id: rowId,
          orderId: orderId,
          ownerUserId: uid,
          shopId: shop.id,
          itemId: product.id,
          quantity: quantity,
          totalMmk: placed.totalMmk,
          status: 'pending',
          createdAt: createdAt,
          farmerPhone: phone,
          regionId: regionId,
          townId: townId,
        );
        try {
          await store.upsertCache(uid, savedRow);
        } catch (_) {}
        _notifyLocalChange();
      }
      return placed;
    } catch (error) {
      if (error is AppwriteException && error.code == 429) {
        throw const OrderException(
          'rate_limited',
          'The shop service is receiving too many orders right now. Please wait a moment and try again.',
        );
      }
      if (store != null &&
          isOfflineNetworkError(error) &&
          localPrice != null &&
          localPrice >= 0) {
        final maxQueued =
            guard?.maxQueuedOrders ?? ShopOrderRateGuard.defaultMaxQueuedOrders;
        if (store.readQueue(uid).length >= maxQueued) {
          throw const OrderException(
            'queue_full',
            'Too many orders are waiting to sync. Connect to the internet and try again.',
          );
        }
        final total = (localPrice * quantity).round();
        final queued = OrderRow(
          id: rowId,
          orderId: orderId,
          ownerUserId: uid,
          shopId: shop.id,
          itemId: product.id,
          quantity: quantity,
          totalMmk: total,
          status: 'pending',
          createdAt: createdAt,
          farmerPhone: phone,
          regionId: regionId,
          townId: townId,
          queued: true,
        );
        try {
          await store.enqueue(uid, queued);
          await store.upsertCache(uid, queued);
        } catch (_) {
          throw error;
        }
        _notifyLocalChange();
        _requestSync();
        return PlacedOrder(
          rowId: rowId,
          orderId: orderId,
          quantity: quantity,
          totalMmk: total,
          unitPrice: localPrice,
          queued: true,
        );
      }
      rethrow;
    }
  }

  Future<PlacedOrder> _commitOrder({
    required String uid,
    required String shopId,
    required String productId,
    required int quantity,
    required String rowId,
    required String orderId,
    required String farmerPhone,
    required String regionId,
    required String townId,
    required String createdAt,
    double? fallbackUnitPrice,
    int? fixedTotal,
  }) async {
    final transaction = await _tables.createTransaction();
    try {
      final models.Row current;
      try {
        current = await _tables.getRow(
          databaseId: AppwriteConfig.databaseId,
          tableId: kProductsTableId,
          rowId: productId,
          transactionId: transaction.$id,
        );
      } on AppwriteException catch (error) {
        if (error.code == 404) {
          throw const OrderException(
            'unavailable',
            'This product is no longer available.',
          );
        }
        rethrow;
      }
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
      if (liveShopId != null && liveShopId.isNotEmpty && liveShopId != shopId) {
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

      final int total;
      final double receiptUnitPrice;
      if (fixedTotal != null) {
        if (livePrice != null && livePrice < 0) {
          throw const OrderException(
            'invalid_price',
            'This product has no valid price yet.',
          );
        }
        total = fixedTotal;
        receiptUnitPrice = quantity > 0 ? total / quantity : 0;
      } else {
        final unitPrice = livePrice ?? fallbackUnitPrice;
        if (unitPrice == null || unitPrice < 0) {
          throw const OrderException(
            'invalid_price',
            'This product has no valid price yet.',
          );
        }
        total = (unitPrice * quantity).round();
        receiptUnitPrice = unitPrice;
      }

      final remaining = liveStock - quantity;

      await _tables.updateRow(
        databaseId: AppwriteConfig.databaseId,
        tableId: kProductsTableId,
        rowId: productId,
        data: {'stock': remaining},
        transactionId: transaction.$id,
      );

      final row = await _tables.createRow(
        databaseId: AppwriteConfig.databaseId,
        tableId: AppwriteConfig.shopOrdersCollectionId,
        rowId: rowId,
        transactionId: transaction.$id,
        data: {
          'order_id': orderId,
          'owner_user_id': uid,
          'shop_id': shopId,
          'item_id': productId,
          'quantity': quantity,
          'total_mmk': total,
          'status': 'pending',
          'created_at': createdAt,
          'farmer_phone': farmerPhone,
          'region_id': regionId,
          'town_id': townId,
        },
      );

      // Record the stock reservation in the shared inventory ledger in the
      // same transaction. Production keeps `inventory_transactions` admin-only
      // (rowSecurity with superadmin/departmentadmin labels), so anonymous
      // farmer writes fall back gracefully instead of rolling back the order.
      final actorId = uid.length > 36 ? uid.substring(0, 36) : uid;
      try {
        await _tables.createRow(
          databaseId: AppwriteConfig.databaseId,
          tableId: AppwriteConfig.inventoryTransactionsTableId,
          rowId: deterministicRowId('inventory_tx', rowId),
          transactionId: transaction.$id,
          data: {
            'shopId': shopId,
            'productId': productId,
            'quantity': -quantity,
            'reason': 'Order reservation',
            'actorId': actorId,
            'orderId': rowId,
          },
        );
      } on AppwriteException catch (error) {
        if (error.code != 401 && error.code != 403) rethrow;
      }

      await _tables.updateTransaction(
        transactionId: transaction.$id,
        commit: true,
      );
      return PlacedOrder(
        rowId: row.$id,
        orderId: orderId,
        quantity: quantity,
        totalMmk: total,
        unitPrice: receiptUnitPrice,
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

  /// Cancels a pending order owned by [userId]. Queued offline orders are
  /// removed from the sync queue and cached as cancelled locally. Online
  /// pending orders are cancelled atomically: the order row is marked
  /// `cancelled`, its reserved stock is restored, and a best-effort reversal
  /// entry is appended to the inventory ledger.
  Future<OrderRow> cancelOrder({
    required String userId,
    required String rowId,
  }) async {
    final uid = userId.trim();
    if (uid.isEmpty) {
      throw const OrderException(
        'missing_user',
        'Your farmer profile is not ready yet.',
      );
    }
    final rid = rowId.trim();
    if (rid.isEmpty) {
      throw const OrderException('not_found', 'This order no longer exists.');
    }
    final store = _localStore;
    if (store != null) {
      final queued = store.readQueue(uid);
      final index = queued.indexWhere((row) => row.id == rid);
      if (index >= 0) {
        final order = queued[index];
        final owner = order.ownerUserId.trim().isEmpty
            ? uid
            : order.ownerUserId.trim();
        if (owner != uid) {
          throw const OrderException(
            'not_owner',
            'You can only cancel your own orders.',
          );
        }
        if (!order.canCancel) {
          throw const OrderException(
            'not_cancellable',
            'Only pending orders can be cancelled.',
          );
        }
        final cancelled = order.copyWith(status: 'cancelled', queued: false);
        try {
          await store.removeQueued(uid, rid);
          await store.upsertCache(uid, cancelled);
        } catch (_) {
          // Local persistence is best effort.
        }
        _notifyLocalChange();
        return cancelled;
      }
    }

    models.Transaction? transaction;
    try {
      transaction = await _tables.createTransaction();
      final models.Row current;
      try {
        current = await _tables.getRow(
          databaseId: AppwriteConfig.databaseId,
          tableId: AppwriteConfig.shopOrdersCollectionId,
          rowId: rid,
          transactionId: transaction.$id,
        );
      } on AppwriteException catch (error) {
        if (error.code == 404) {
          throw const OrderException(
            'not_found',
            'This order no longer exists.',
          );
        }
        rethrow;
      }
      final order = OrderRow.fromRow(current.data, current.$id);
      if (order.ownerUserId.trim() != uid) {
        throw const OrderException(
          'not_owner',
          'You can only cancel your own orders.',
        );
      }
      if (!order.canCancel) {
        throw const OrderException(
          'not_cancellable',
          'Only pending orders can be cancelled.',
        );
      }
      final quantity = order.quantity;
      if (quantity > 0 && order.itemId.trim().isNotEmpty) {
        var productFound = true;
        int? liveStock;
        try {
          final productRow = await _tables.getRow(
            databaseId: AppwriteConfig.databaseId,
            tableId: kProductsTableId,
            rowId: order.itemId,
            transactionId: transaction.$id,
          );
          liveStock = (productRow.data['stock'] as num?)?.toInt();
        } on AppwriteException catch (error) {
          if (error.code != 404) rethrow;
          productFound = false;
        }
        if (productFound && liveStock != null) {
          await _tables.updateRow(
            databaseId: AppwriteConfig.databaseId,
            tableId: kProductsTableId,
            rowId: order.itemId,
            data: {'stock': liveStock + quantity},
            transactionId: transaction.$id,
          );
        }
      }
      await _tables.updateRow(
        databaseId: AppwriteConfig.databaseId,
        tableId: AppwriteConfig.shopOrdersCollectionId,
        rowId: rid,
        data: {'status': 'cancelled'},
        transactionId: transaction.$id,
      );
      final actorId = uid.length > 36 ? uid.substring(0, 36) : uid;
      try {
        await _tables.createRow(
          databaseId: AppwriteConfig.databaseId,
          tableId: AppwriteConfig.inventoryTransactionsTableId,
          rowId: deterministicRowId('inventory_tx', '$rid|cancel'),
          transactionId: transaction.$id,
          data: {
            'shopId': order.shopId,
            'productId': order.itemId,
            'quantity': quantity,
            'reason': 'Order cancellation',
            'actorId': actorId,
            'orderId': rid,
          },
        );
      } on AppwriteException catch (error) {
        if (error.code != 401 && error.code != 403) rethrow;
      }
      await _tables.updateTransaction(
        transactionId: transaction.$id,
        commit: true,
      );
      final cancelled = order.copyWith(status: 'cancelled', queued: false);
      if (store != null) {
        try {
          await store.upsertCache(uid, cancelled);
        } catch (_) {
          // Cache updates are best effort.
        }
        _notifyLocalChange();
      }
      return cancelled;
    } catch (error) {
      if (transaction != null) {
        try {
          await _tables.updateTransaction(
            transactionId: transaction.$id,
            rollback: true,
          );
        } catch (_) {
          // The transaction may already have expired or rolled back.
        }
      }
      if (error is OrderException) rethrow;
      if (isOfflineNetworkError(error)) {
        throw const OrderException(
          'offline',
          'Connect to the internet to cancel this order.',
        );
      }
      rethrow;
    }
  }

  Future<List<OrderRow>> listForUser(String userId, {int limit = 50}) async {
    final page = await listForUserPage(userId, limit: limit);
    return page.rows.take(limit).toList(growable: false);
  }

  /// Cursor-paginated order history ordered newest first. Fetches one extra
  /// row to report whether another page exists without an extra request.
  Future<OrderPage> listForUserPage(
    String userId, {
    int limit = 20,
    String? cursor,
  }) async {
    if (limit < 1 || limit > 100) {
      throw ArgumentError.value(limit, 'limit', 'Must be 1..100');
    }
    final uid = userId.trim();
    final storeKey = uid.isEmpty ? userId : uid;
    final store = _localStore;
    final currentCursor = (cursor ?? '').trim();
    final firstPage = currentCursor.isEmpty;
    try {
      final res = await _tables.listRows(
        databaseId: AppwriteConfig.databaseId,
        tableId: AppwriteConfig.shopOrdersCollectionId,
        queries: [
          Query.equal('owner_user_id', [userId]),
          Query.orderDesc('created_at'),
          if (!firstPage) Query.cursorAfter(currentCursor),
          Query.limit(limit + 1),
        ],
      );
      final fetched = res.rows
          .map((r) => OrderRow.fromRow(r.data, r.$id))
          .toList(growable: false);
      final hasMore = fetched.length > limit;
      final serverRows = fetched.take(limit).toList(growable: false);
      final nextCursor = hasMore && serverRows.isNotEmpty
          ? serverRows.last.id
          : null;
      if (store == null) {
        return OrderPage(
          rows: serverRows,
          hasMore: hasMore,
          nextCursor: nextCursor,
        );
      }
      await _cacheOrderPage(store, storeKey, serverRows, firstPage: firstPage);
      final merged = firstPage
          ? _mergeOrders(serverRows, store.readQueue(storeKey))
          : serverRows;
      return OrderPage(rows: merged, hasMore: hasMore, nextCursor: nextCursor);
    } catch (error) {
      if (store != null && isOfflineNetworkError(error)) {
        return _offlineOrderPage(store, storeKey, cursor: cursor, limit: limit);
      }
      rethrow;
    }
  }

  Future<void> _cacheOrderPage(
    ShopOrderLocalStore store,
    String storeKey,
    List<OrderRow> rows, {
    required bool firstPage,
  }) async {
    try {
      final existing = store.readCache(storeKey);
      final pageById = {for (final row in rows) row.id: row};
      final result = <OrderRow>[];
      if (firstPage) {
        result.addAll(rows);
        final seen = {for (final row in rows) row.id};
        for (final row in existing) {
          if (seen.add(row.id)) result.add(row);
        }
      } else {
        final seen = <String>{};
        for (final row in existing) {
          result.add(pageById[row.id] ?? row);
          seen.add(row.id);
        }
        for (final row in rows) {
          if (seen.add(row.id)) result.add(row);
        }
      }
      await store.writeCache(storeKey, result);
    } catch (_) {
      // Cache updates are best effort.
    }
  }

  OrderPage _offlineOrderPage(
    ShopOrderLocalStore store,
    String storeKey, {
    String? cursor,
    required int limit,
  }) {
    final queued = store.readQueue(storeKey);
    final queuedIds = {for (final row in queued) row.id};
    final cached = store
        .readCache(storeKey)
        .where((row) => !queuedIds.contains(row.id))
        .toList(growable: false);
    final merged = _mergeOrders(cached, queued);
    final currentCursor = (cursor ?? '').trim();
    final firstPage = currentCursor.isEmpty;
    var start = 0;
    if (!firstPage) {
      final index = merged.indexWhere((row) => row.id == currentCursor);
      if (index < 0) {
        return const OrderPage(rows: [], hasMore: false);
      }
      start = index + 1;
    }
    final candidates = <OrderRow>[];
    for (var i = start; i < merged.length; i++) {
      final row = merged[i];
      // Queued rows are only merged into the first page; later pages paginate
      // cached server rows so a local row is never sent as a cursor.
      if (!firstPage && queuedIds.contains(row.id)) continue;
      candidates.add(row);
    }
    final end = candidates.length > limit ? limit : candidates.length;
    final rows = candidates.sublist(0, end);
    final hasMore = end < candidates.length;
    return OrderPage(
      rows: rows,
      hasMore: hasMore,
      nextCursor: hasMore && rows.isNotEmpty ? rows.last.id : null,
    );
  }

  Future<List<OrderRow>> listForUserAtShop(String userId, String shopId) async {
    final uid = userId.trim();
    final storeKey = uid.isEmpty ? userId : uid;
    final store = _localStore;
    try {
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
      final serverRows = res.rows
          .map((r) => OrderRow.fromRow(r.data, r.$id))
          .toList(growable: false);
      if (store == null) return serverRows;
      for (final row in serverRows) {
        try {
          await store.upsertCache(storeKey, row);
        } catch (_) {}
      }
      final queued = store
          .readQueue(storeKey)
          .where((row) => row.shopId == shopId)
          .toList(growable: false);
      final merged = _mergeOrders(serverRows, queued);
      return merged.take(20).toList(growable: false);
    } catch (error) {
      if (store != null && isOfflineNetworkError(error)) {
        final queued = store
            .readQueue(storeKey)
            .where((row) => row.shopId == shopId)
            .toList(growable: false);
        final queuedIds = {for (final row in queued) row.id};
        final cached = store
            .readCache(storeKey)
            .where((row) => row.shopId == shopId && !queuedIds.contains(row.id))
            .toList(growable: false);
        final merged = _mergeOrders(cached, queued);
        return merged.take(20).toList(growable: false);
      }
      rethrow;
    }
  }

  List<OrderRow> _mergeOrders(
    List<OrderRow> serverRows,
    List<OrderRow> queued,
  ) {
    final byId = {for (final row in serverRows) row.id: row};
    final combined = <OrderRow>[];
    for (final row in queued) {
      if (byId.containsKey(row.id)) continue;
      combined.add(row);
    }
    combined.addAll(serverRows);
    combined.sort((a, b) {
      final ad = DateTime.tryParse(a.createdAt ?? '');
      final bd = DateTime.tryParse(b.createdAt ?? '');
      if (ad == null && bd == null) return 0;
      if (ad == null) return 1;
      if (bd == null) return -1;
      return bd.compareTo(ad);
    });
    return combined;
  }
}

/// Syncs locally queued offline orders in the background. Kept as an
/// extension so the public [ShopOrderRepository] interface stays unchanged.
extension ShopOrderSyncExtension on ShopOrderRepository {
  Future<int> syncPending(String userId) async {
    final store = _localStore;
    if (store == null) return 0;
    final uid = userId.trim();
    final storeKey = uid.isEmpty ? userId : uid;
    final queued = List<OrderRow>.of(store.readQueue(storeKey));
    var synced = 0;
    Object? firstError;
    StackTrace? firstStack;

    for (final order in queued) {
      final owner = order.ownerUserId.trim().isEmpty
          ? storeKey
          : order.ownerUserId.trim();
      try {
        // If the deterministic row already exists, the previous attempt
        // committed the order even if its response was lost.
        try {
          final existing = await _tables.getRow(
            databaseId: AppwriteConfig.databaseId,
            tableId: AppwriteConfig.shopOrdersCollectionId,
            rowId: order.id,
          );
          final serverRow = OrderRow.fromRow(existing.data, existing.$id);
          await store.removeQueued(storeKey, order.id);
          await store.upsertCache(storeKey, serverRow);
          synced++;
          _notifyLocalChange();
          continue;
        } on AppwriteException catch (error) {
          if (error.code != 404) rethrow;
        }

        final createdAt = (order.createdAt ?? '').trim().isEmpty
            ? DateTime.now().toUtc().toIso8601String()
            : order.createdAt!;
        final receipt = await _commitOrder(
          uid: owner,
          shopId: order.shopId,
          productId: order.itemId,
          quantity: order.quantity,
          rowId: order.id,
          orderId: order.orderId,
          farmerPhone: order.farmerPhone ?? '',
          regionId: order.regionId ?? '',
          townId: order.townId ?? '',
          createdAt: createdAt,
          fixedTotal: order.totalMmk,
        );
        final saved = OrderRow(
          id: order.id,
          orderId: order.orderId,
          ownerUserId: owner,
          shopId: order.shopId,
          itemId: order.itemId,
          quantity: order.quantity,
          totalMmk: receipt.totalMmk,
          status: order.status.trim().isEmpty ? 'pending' : order.status,
          createdAt: createdAt,
          farmerPhone: order.farmerPhone,
          regionId: order.regionId,
          townId: order.townId,
        );
        await store.removeQueued(storeKey, order.id);
        await store.upsertCache(storeKey, saved);
        synced++;
        _notifyLocalChange();
      } on AppwriteException catch (error) {
        if (error.code == 409) {
          await store.removeQueued(storeKey, order.id);
          await store.upsertCache(
            storeKey,
            OrderRow(
              id: order.id,
              orderId: order.orderId,
              ownerUserId: owner,
              shopId: order.shopId,
              itemId: order.itemId,
              quantity: order.quantity,
              totalMmk: order.totalMmk,
              status: order.status.trim().isEmpty ? 'pending' : order.status,
              createdAt: order.createdAt,
              farmerPhone: order.farmerPhone,
              regionId: order.regionId,
              townId: order.townId,
            ),
          );
          synced++;
          _notifyLocalChange();
        } else {
          firstError ??= error;
          firstStack ??= StackTrace.current;
        }
      } catch (error, stack) {
        firstError ??= error;
        firstStack ??= stack;
      }
    }

    if (firstError != null) {
      Error.throwWithStackTrace(firstError, firstStack ?? StackTrace.current);
    }
    return synced;
  }
}

final shopOrderRepositoryProvider = Provider<ShopOrderRepository>((ref) {
  final prefs = ref.watch(sharedPreferencesProvider);
  final store = ShopOrderLocalStore(prefs: prefs);
  return ShopOrderRepository(
    ref.watch(appwriteTablesDbProvider),
    localStore: store,
    onLocalChange: () {
      try {
        ref.read(syncRevisionProvider.notifier).bump();
      } catch (_) {}
    },
    onSyncRequested: () => requestSync(ref, const SyncRequest(orders: true)),
  );
});

import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import 'shop_order_repository.dart';

/// Local cache of shop orders and queued offline checkouts per farmer.
class ShopOrderLocalStore {
  ShopOrderLocalStore({required this.prefs});

  final SharedPreferences prefs;

  static const String cacheKey = 'shop_orders_cache_v1';
  static const String queueKey = 'shop_orders_queue_v1';

  List<OrderRow> readCache(String userId) => _readList(cacheKey, userId);

  List<OrderRow> readQueue(String userId) => _readList(queueKey, userId);

  Future<void> writeCache(String userId, List<OrderRow> rows) =>
      _writeList(cacheKey, userId, rows);

  Future<void> writeQueue(String userId, List<OrderRow> rows) =>
      _writeList(queueKey, userId, rows);

  Future<void> upsertCache(String userId, OrderRow row) async {
    final rows = List<OrderRow>.of(readCache(userId));
    final index = rows.indexWhere((item) => item.id == row.id);
    if (index >= 0) {
      rows[index] = row;
    } else {
      rows.insert(0, row);
    }
    await writeCache(userId, rows);
  }

  Future<void> enqueue(String userId, OrderRow row) async {
    final rows = List<OrderRow>.of(readQueue(userId));
    final index = rows.indexWhere((item) => item.id == row.id);
    if (index >= 0) {
      rows[index] = row;
    } else {
      rows.add(row);
    }
    await writeQueue(userId, rows);
  }

  Future<void> removeQueued(String userId, String rowId) async {
    final rows = List<OrderRow>.of(readQueue(userId))
      ..removeWhere((item) => item.id == rowId);
    await writeQueue(userId, rows);
  }

  List<OrderRow> _readList(String key, String userId) {
    try {
      final raw = prefs.getString(key);
      if (raw == null || raw.isEmpty) return const <OrderRow>[];
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return const <OrderRow>[];
      final entries = decoded[userId];
      if (entries is! List) return const <OrderRow>[];
      final rows = <OrderRow>[];
      for (final item in entries) {
        if (item is! Map) continue;
        try {
          rows.add(_fromMap(Map<String, dynamic>.from(item)));
        } catch (_) {
          // Ignore corrupt local entries.
        }
      }
      return rows;
    } catch (_) {
      return const <OrderRow>[];
    }
  }

  Future<void> _writeList(String key, String userId, List<OrderRow> rows) async {
    try {
      final map = <String, dynamic>{};
      final raw = prefs.getString(key);
      if (raw != null && raw.isNotEmpty) {
        final decoded = jsonDecode(raw);
        if (decoded is Map) map.addAll(Map<String, dynamic>.from(decoded));
      }
      map[userId] = rows.map(_toMap).toList(growable: false);
      await prefs.setString(key, jsonEncode(map));
    } catch (_) {
      // Local persistence is best effort.
    }
  }

  Map<String, dynamic> _toMap(OrderRow row) => {
    'id': row.id,
    'order_id': row.orderId,
    'owner_user_id': row.ownerUserId,
    'shop_id': row.shopId,
    'item_id': row.itemId,
    'quantity': row.quantity,
    'total_mmk': row.totalMmk,
    'status': row.status,
    'created_at': row.createdAt,
    'farmer_phone': row.farmerPhone,
    'region_id': row.regionId,
    'town_id': row.townId,
    'queued': row.queued,
  };

  OrderRow _fromMap(Map<String, dynamic> map) {
    return OrderRow(
      id: (map['id'] as String?) ?? '',
      orderId: (map['order_id'] as String?) ?? '',
      ownerUserId: (map['owner_user_id'] as String?) ?? '',
      shopId: (map['shop_id'] as String?) ?? '',
      itemId: (map['item_id'] as String?) ?? '',
      quantity: (map['quantity'] as num?)?.toInt() ?? 0,
      totalMmk: (map['total_mmk'] as num?)?.toInt() ?? 0,
      status: (map['status'] as String?) ?? '',
      createdAt: map['created_at'] as String?,
      farmerPhone: map['farmer_phone'] as String?,
      regionId: map['region_id'] as String?,
      townId: map['town_id'] as String?,
      queued: map['queued'] == true,
    );
  }
}

import 'dart:io';

import 'package:appwrite/appwrite.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:taung_thu_meit_swe/core/services/disease/disease_data_service.dart';
import 'package:taung_thu_meit_swe/core/services/location/myanmar_locations.dart';
import 'package:taung_thu_meit_swe/core/services/shops/shop_order_local_store.dart';
import 'package:taung_thu_meit_swe/core/services/shops/shop_order_rate_guard.dart';
import 'package:taung_thu_meit_swe/core/services/shops/shop_order_repository.dart';
import 'package:taung_thu_meit_swe/core/services/sync/sync_hooks.dart';

import '../helpers/fake_tables_db.dart';

final _shop = Shop(id: 'shop-1', name: 'Taungoo Agro', status: 'verified');

Product _product({
  String id = 'product-1',
  double? price = 5000,
  int? stock = 5,
}) {
  return Product(
    id: id,
    name: 'Fungicide',
    price: price,
    stock: stock,
    unit: 'bottle',
    shopId: 'shop-1',
    available: true,
    status: 'active',
    approvalStatus: 'approved',
  );
}

void _seedProduct(
  FakeTablesDB fake, {
  String id = 'product-1',
  double? price = 5000,
  int? stock = 5,
  bool available = true,
  String status = 'active',
  String approvalStatus = 'approved',
  String shopId = 'shop-1',
}) {
  fake.seedRow('products', id, {
    'name': 'Fungicide',
    'price': price,
    'stock': stock,
    'available': available,
    'status': status,
    'approvalStatus': approvalStatus,
    'shopId': shopId,
  });
}

class _OrderHarness {
  _OrderHarness({
    required this.prefs,
    required this.store,
    required this.fake,
    required this.repo,
  });

  final SharedPreferences prefs;
  final ShopOrderLocalStore store;
  final FakeTablesDB fake;
  final ShopOrderRepository repo;
  int localChanges = 0;
  int syncRequests = 0;

  static Future<_OrderHarness> create({
    bool seedProduct = true,
    DateTime Function()? clock,
    int? maxPerMinute,
    int? maxPerHour,
    int? maxQueuedOrders,
  }) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final fake = FakeTablesDB();
    if (seedProduct) _seedProduct(fake);
    final store = ShopOrderLocalStore(prefs: prefs);
    final guard = ShopOrderRateGuard(
      prefs: prefs,
      clock: clock,
      maxPerMinute: maxPerMinute ?? ShopOrderRateGuard.defaultMaxPerMinute,
      maxPerHour: maxPerHour ?? ShopOrderRateGuard.defaultMaxPerHour,
      maxQueuedOrders:
          maxQueuedOrders ?? ShopOrderRateGuard.defaultMaxQueuedOrders,
    );
    late _OrderHarness harness;
    harness = _OrderHarness(
      prefs: prefs,
      store: store,
      fake: fake,
      repo: ShopOrderRepository(
        fake,
        localStore: store,
        rateGuard: guard,
        onLocalChange: () => harness.localChanges++,
        onSyncRequested: () => harness.syncRequests++,
      ),
    );
    return harness;
  }
}

OrderRow _queuedOrder(
  String rowId, {
  String productId = 'product-1',
  int quantity = 2,
  int totalMmk = 10000,
  String createdAt = '2026-12-24T10:00:00.000Z',
  String farmerPhone = '0912345678',
}) {
  return OrderRow(
    id: rowId,
    orderId: 'ORD-12345-${rowId.substring(0, 8)}',
    ownerUserId: 'farmer-1',
    shopId: 'shop-1',
    itemId: productId,
    quantity: quantity,
    totalMmk: totalMmk,
    status: 'pending',
    createdAt: createdAt,
    farmerPhone: farmerPhone,
    regionId: 'bago',
    townId: 'taungoo',
    queued: true,
  );
}

OrderRow _seedServerOrder(
  _OrderHarness h, {
  String rowId = 'order-1',
  String ownerUserId = 'farmer-1',
  String status = 'pending',
  int quantity = 2,
  int totalMmk = 10000,
  String itemId = 'product-1',
  String shopId = 'shop-1',
  String orderId = 'ORD-ORDER-1',
}) {
  h.fake.seedRow('shop_orders', rowId, {
    'order_id': orderId,
    'owner_user_id': ownerUserId,
    'shop_id': shopId,
    'item_id': itemId,
    'quantity': quantity,
    'total_mmk': totalMmk,
    'status': status,
    'created_at': '2026-12-24T10:00:00.000Z',
    'farmer_phone': '0912345678',
    'region_id': 'bago',
    'town_id': 'taungoo',
  });
  return OrderRow(
    id: rowId,
    orderId: orderId,
    ownerUserId: ownerUserId,
    shopId: shopId,
    itemId: itemId,
    quantity: quantity,
    totalMmk: totalMmk,
    status: status,
    createdAt: '2026-12-24T10:00:00.000Z',
    farmerPhone: '0912345678',
    regionId: 'bago',
    townId: 'taungoo',
  );
}

void main() {
  test(
    'online order commits atomically, decrements stock and caches receipt',
    () async {
      final h = await _OrderHarness.create();

      final placed = await h.repo.placeOrderReceipt(
        userId: 'farmer-1',
        shop: _shop,
        product: _product(),
        location: FarmLocation.fallback,
        farmerPhone: '၀၉ ၁၂၃၄ ၅၆၇၈',
        quantity: 2,
      );

      expect(placed.queued, isFalse);
      expect(RegExp(r'^[0-9a-f]{32}$').hasMatch(placed.rowId), isTrue);
      expect(placed.orderId, startsWith('ORD-'));
      expect(placed.orderId, endsWith(placed.rowId.substring(0, 8)));
      expect(placed.quantity, 2);
      expect(placed.totalMmk, 10000);
      expect(placed.unitPrice, 5000);

      expect(h.fake.createTransactionCalls, hasLength(1));
      expect(h.fake.updateTransactionCalls, hasLength(1));
      expect(h.fake.updateTransactionCalls.single.commit, isTrue);
      expect(h.fake.updateTransactionCalls.single.rollback, isNull);
      expect(h.fake.getRowCalls, hasLength(1));
      expect(h.fake.getRowCalls.single.tableId, 'products');
      expect(h.fake.getRowCalls.single.rowId, 'product-1');
      expect(h.fake.getRowCalls.single.transactionId, 'tx-1');
      expect(h.fake.updateCalls, hasLength(1));
      expect(h.fake.updateCalls.single.tableId, 'products');
      expect(h.fake.updateCalls.single.data['stock'], 3);
      expect(h.fake.updateCalls.single.transactionId, 'tx-1');

      final orderCalls = h.fake.createCalls
          .where((call) => call.tableId == 'shop_orders')
          .toList();
      expect(orderCalls, hasLength(1));
      final call = orderCalls.single;
      expect(call.rowId, placed.rowId);
      expect(call.transactionId, 'tx-1');
      expect(call.permissions, isNull);
      expect(call.data['order_id'], placed.orderId);
      expect(call.data['owner_user_id'], 'farmer-1');
      expect(call.data['shop_id'], 'shop-1');
      expect(call.data['item_id'], 'product-1');
      expect(call.data['quantity'], 2);
      expect(call.data['total_mmk'], 10000);
      expect(call.data['status'], 'pending');
      expect(call.data['farmer_phone'], '0912345678');
      expect(call.data['region_id'], 'bago');
      expect(call.data['town_id'], 'taungoo');
      expect((call.data['created_at'] as String).isNotEmpty, isTrue);

      final ledgerCalls = h.fake.createCalls
          .where((call) => call.tableId == 'inventory_transactions')
          .toList();
      expect(ledgerCalls, hasLength(1));
      final ledger = ledgerCalls.single;
      expect(ledger.rowId, deterministicRowId('inventory_tx', placed.rowId));
      expect(ledger.transactionId, 'tx-1');
      expect(ledger.permissions, isNull);
      expect(ledger.data['shopId'], 'shop-1');
      expect(ledger.data['productId'], 'product-1');
      expect(ledger.data['quantity'], -2);
      expect(ledger.data['reason'], 'Order reservation');
      expect(ledger.data['actorId'], 'farmer-1');
      expect(ledger.data['orderId'], placed.rowId);
      expect(h.fake.rowsOf('inventory_transactions'), hasLength(1));

      expect(h.fake.rowsOf('products').single['stock'], 3);
      expect(h.fake.rowsOf('shop_orders'), hasLength(1));
      expect(h.store.readQueue('farmer-1'), isEmpty);
      final cached = h.store.readCache('farmer-1');
      expect(cached, hasLength(1));
      expect(cached.single.id, placed.rowId);
      expect(cached.single.queued, isFalse);
      expect(cached.single.totalMmk, 10000);
      expect(cached.single.farmerPhone, '0912345678');
      expect(h.localChanges, 1);
      expect(h.syncRequests, 0);
    },
  );

  test('offline order rolls back stock, queues a deterministic order and lists it locally', () async {
    final h = await _OrderHarness.create();
    h.fake.onCreateRow = (table, rowId, data) {
      if (table == 'shop_orders') {
        throw const SocketException('offline');
      }
      return null;
    };

    final placed = await h.repo.placeOrderReceipt(
      userId: 'farmer-1',
      shop: _shop,
      product: _product(),
      location: FarmLocation.fallback,
      farmerPhone: '0912345678',
      quantity: 2,
    );

    expect(placed.queued, isTrue);
    expect(RegExp(r'^[0-9a-f]{32}$').hasMatch(placed.rowId), isTrue);
    expect(placed.orderId, endsWith(placed.rowId.substring(0, 8)));
    expect(placed.quantity, 2);
    expect(placed.totalMmk, 10000);
    expect(placed.unitPrice, 5000);

    // Failed transaction must roll back its stock decrement.
    expect(h.fake.rowsOf('products').single['stock'], 5);
    expect(h.fake.rowsOf('shop_orders'), isEmpty);
    expect(h.fake.createTransactionCalls, hasLength(1));
    expect(h.fake.updateTransactionCalls, hasLength(1));
    expect(h.fake.updateTransactionCalls.single.rollback, isTrue);
    expect(h.fake.updateTransactionCalls.single.commit, isNull);

    final queued = h.store.readQueue('farmer-1');
    expect(queued, hasLength(1));
    final row = queued.single;
    expect(row.id, placed.rowId);
    expect(row.orderId, placed.orderId);
    expect(row.ownerUserId, 'farmer-1');
    expect(row.shopId, 'shop-1');
    expect(row.itemId, 'product-1');
    expect(row.quantity, 2);
    expect(row.totalMmk, 10000);
    expect(row.status, 'pending');
    expect(row.createdAt, isNotNull);
    expect(row.farmerPhone, '0912345678');
    expect(row.regionId, 'bago');
    expect(row.townId, 'taungoo');
    expect(row.queued, isTrue);
    expect(row.hasFarmerPhone, isTrue);
    expect(h.store.readCache('farmer-1').single.id, placed.rowId);
    expect(h.store.readCache('farmer-1').single.queued, isTrue);
    expect(h.localChanges, 1);
    expect(h.syncRequests, 1);

    h.fake.onListRows = (table, queries) {
      if (table == 'shop_orders') {
        return AppwriteException('Offline', null, 'network_error');
      }
      return null;
    };
    final localOrders = await h.repo.listForUser('farmer-1');
    expect(localOrders, hasLength(1));
    expect(localOrders.single.id, placed.rowId);
    expect(localOrders.single.queued, isTrue);
    expect(localOrders.single.totalMmk, 10000);
    final atShop = await h.repo.listForUserAtShop('farmer-1', 'shop-1');
    expect(atShop, hasLength(1));
    expect(atShop.single.id, placed.rowId);
    expect(atShop.single.queued, isTrue);
    expect(await h.repo.listForUserAtShop('farmer-1', 'shop-2'), isEmpty);
  });

  test('syncPending replays a queued order once with its fixed total and stored ids', () async {
    final h = await _OrderHarness.create();
    h.fake.onCreateRow = (table, rowId, data) {
      if (table == 'shop_orders') {
        throw const SocketException('offline');
      }
      return null;
    };
    final placed = await h.repo.placeOrderReceipt(
      userId: 'farmer-1',
      shop: _shop,
      product: _product(),
      location: FarmLocation.fallback,
      farmerPhone: '0912345678',
      quantity: 2,
    );
    final queued = h.store.readQueue('farmer-1').single;
    h.fake.onCreateRow = null;
    h.fake.createCalls.clear();
    h.fake.getRowCalls.clear();
    h.fake.updateCalls.clear();
    h.fake.updateTransactionCalls.clear();
    h.fake.createTransactionCalls.clear();

    expect(await h.repo.syncPending('farmer-1'), 1);

    expect(h.fake.createTransactionCalls, hasLength(1));
    expect(h.fake.updateTransactionCalls, hasLength(1));
    expect(h.fake.updateTransactionCalls.single.commit, isTrue);
    expect(h.fake.getRowCalls.map((call) => call.tableId), [
      'shop_orders',
      'products',
    ]);
    expect(h.fake.getRowCalls.first.transactionId, isNull);
    final txId = h.fake.getRowCalls.last.transactionId;
    expect(txId, isNotNull);
    expect(txId, isNotEmpty);
    expect(h.fake.getRowCalls.last.rowId, 'product-1');

    final orderCreate = h.fake.createCalls
        .where((call) => call.tableId == 'shop_orders')
        .single;
    expect(orderCreate.rowId, placed.rowId);
    expect(orderCreate.permissions, isNull);
    expect(orderCreate.transactionId, txId);
    expect(orderCreate.data['order_id'], queued.orderId);
    expect(orderCreate.data['created_at'], queued.createdAt);
    expect(orderCreate.data['total_mmk'], 10000);
    expect(orderCreate.data['owner_user_id'], 'farmer-1');
    expect(orderCreate.data['farmer_phone'], '0912345678');
    expect(orderCreate.data['region_id'], 'bago');
    expect(orderCreate.data['town_id'], 'taungoo');
    final ledgerCreate = h.fake.createCalls
        .where((call) => call.tableId == 'inventory_transactions')
        .single;
    expect(
      ledgerCreate.rowId,
      deterministicRowId('inventory_tx', placed.rowId),
    );
    expect(ledgerCreate.transactionId, txId);
    expect(ledgerCreate.data['quantity'], -2);
    expect(ledgerCreate.data['orderId'], placed.rowId);

    expect(h.fake.rowsOf('products').single['stock'], 3);
    final orders = h.fake.rowsOf('shop_orders');
    expect(orders, hasLength(1));
    expect(orders.single['order_id'], placed.orderId);
    expect(orders.single['total_mmk'], 10000);

    expect(h.store.readQueue('farmer-1'), isEmpty);
    final cached = h.store.readCache('farmer-1').single;
    expect(cached.id, placed.rowId);
    expect(cached.orderId, placed.orderId);
    expect(cached.queued, isFalse);
    expect(cached.totalMmk, 10000);
    expect(cached.farmerPhone, '0912345678');
    expect(h.localChanges, 2);

    expect(await h.repo.syncPending('farmer-1'), 0);
    expect(h.fake.createTransactionCalls, hasLength(1));
    expect(h.fake.createCalls, hasLength(2));
  });

  test('syncPending clears a queued order when its deterministic row already exists', () async {
    final h = await _OrderHarness.create();
    final rowId = deterministicRowId('shop_order', 'farmer-1|attempt-1');
    final queued = _queuedOrder(rowId);
    await h.store.enqueue('farmer-1', queued);
    h.fake.seedRow('shop_orders', rowId, {
      'order_id': queued.orderId,
      'owner_user_id': 'farmer-1',
      'shop_id': 'shop-1',
      'item_id': 'product-1',
      'quantity': 2,
      'total_mmk': 10000,
      'status': 'pending',
      'created_at': queued.createdAt,
      'farmer_phone': '0912345678',
      'region_id': 'bago',
      'town_id': 'taungoo',
    });

    expect(await h.repo.syncPending('farmer-1'), 1);

    expect(h.fake.createTransactionCalls, isEmpty);
    expect(h.fake.rowsOf('products').single['stock'], 5);
    expect(h.store.readQueue('farmer-1'), isEmpty);
    final cached = h.store.readCache('farmer-1').single;
    expect(cached.id, rowId);
    expect(cached.queued, isFalse);
    expect(cached.totalMmk, 10000);
    expect(h.localChanges, 1);
  });

  test(
    'syncPending treats a 409 create conflict as synced after rollback',
    () async {
      final h = await _OrderHarness.create();
      final rowId = deterministicRowId('shop_order', 'farmer-1|attempt-2');
      final queued = _queuedOrder(rowId);
      await h.store.enqueue('farmer-1', queued);
      h.fake.seedRow('shop_orders', rowId, {
        'order_id': queued.orderId,
        'owner_user_id': 'farmer-1',
        'shop_id': 'shop-1',
        'item_id': 'product-1',
        'quantity': 2,
        'total_mmk': 10000,
        'status': 'pending',
        'created_at': queued.createdAt,
        'farmer_phone': '0912345678',
        'region_id': 'bago',
        'town_id': 'taungoo',
      });
      h.fake.onGetRow = (table, id) {
        if (table == 'shop_orders') {
          return AppwriteException('Not found', 404, 'row_not_found');
        }
        return null;
      };

      expect(await h.repo.syncPending('farmer-1'), 1);

      expect(h.fake.createTransactionCalls, hasLength(1));
      expect(h.fake.updateTransactionCalls, hasLength(1));
      expect(h.fake.updateTransactionCalls.single.rollback, isTrue);
      expect(h.fake.rowsOf('products').single['stock'], 5);
      expect(h.store.readQueue('farmer-1'), isEmpty);
      final cached = h.store.readCache('farmer-1').single;
      expect(cached.id, rowId);
      expect(cached.queued, isFalse);
      expect(cached.totalMmk, 10000);
      expect(cached.farmerPhone, '0912345678');
    },
  );

  test('syncPending keeps an order queued on stock failure and succeeds after restock', () async {
    final h = await _OrderHarness.create();
    h.fake.onCreateRow = (table, rowId, data) {
      if (table == 'shop_orders') {
        throw const SocketException('offline');
      }
      return null;
    };
    final placed = await h.repo.placeOrderReceipt(
      userId: 'farmer-1',
      shop: _shop,
      product: _product(),
      location: FarmLocation.fallback,
      farmerPhone: '0912345678',
      quantity: 2,
    );
    h.fake.onCreateRow = null;
    _seedProduct(h.fake, stock: 1);

    await expectLater(
      h.repo.syncPending('farmer-1'),
      throwsA(
        isA<OrderException>().having((e) => e.code, 'code', 'out_of_stock'),
      ),
    );
    expect(h.store.readQueue('farmer-1'), hasLength(1));
    expect(h.store.readQueue('farmer-1').single.id, placed.rowId);
    expect(h.fake.rowsOf('shop_orders'), isEmpty);
    expect(h.fake.rowsOf('products').single['stock'], 1);
    expect(h.fake.updateTransactionCalls.last.rollback, isTrue);

    _seedProduct(h.fake, stock: 5);
    expect(await h.repo.syncPending('farmer-1'), 1);
    expect(h.store.readQueue('farmer-1'), isEmpty);
    expect(h.fake.rowsOf('shop_orders'), hasLength(1));
    expect(h.fake.rowsOf('products').single['stock'], 3);
  });

  test('non-network checkout failures never queue and missing price never queues offline', () async {
    final h = await _OrderHarness.create();
    _seedProduct(h.fake, stock: 0);

    await expectLater(
      h.repo.placeOrderReceipt(
        userId: 'farmer-1',
        shop: _shop,
        product: _product(stock: 0),
        farmerPhone: '0912345678',
      ),
      throwsA(
        isA<OrderException>().having((e) => e.code, 'code', 'out_of_stock'),
      ),
    );
    expect(h.store.readQueue('farmer-1'), isEmpty);
    expect(h.store.readCache('farmer-1'), isEmpty);
    expect(h.syncRequests, 0);
    expect(h.fake.updateTransactionCalls.last.rollback, isTrue);

    h.fake.onCreateTransaction = () => const SocketException('offline');
    await expectLater(
      h.repo.placeOrderReceipt(
        userId: 'farmer-1',
        shop: _shop,
        product: _product(price: null),
        farmerPhone: '0912345678',
      ),
      throwsA(isA<SocketException>()),
    );
    expect(h.store.readQueue('farmer-1'), isEmpty);
    expect(h.syncRequests, 0);

    h.fake.onCreateTransaction = () =>
        AppwriteException('Bad request', 400, 'general_bad_request');
    await expectLater(
      h.repo.placeOrderReceipt(
        userId: 'farmer-1',
        shop: _shop,
        product: _product(),
        farmerPhone: '0912345678',
      ),
      throwsA(isA<AppwriteException>()),
    );
    expect(h.store.readQueue('farmer-1'), isEmpty);
    expect(h.syncRequests, 0);
  });

  test('syncPending continues after one order fails and retries only the failed one', () async {
    final h = await _OrderHarness.create();
    _seedProduct(h.fake, id: 'product-1', stock: 5);
    _seedProduct(h.fake, id: 'product-2', price: 3000, stock: 5);
    h.fake.onCreateRow = (table, rowId, data) {
      if (table == 'shop_orders') {
        throw const SocketException('offline');
      }
      return null;
    };
    final first = await h.repo.placeOrderReceipt(
      userId: 'farmer-1',
      shop: _shop,
      product: _product(id: 'product-1'),
      farmerPhone: '0912345678',
      quantity: 2,
    );
    final second = await h.repo.placeOrderReceipt(
      userId: 'farmer-1',
      shop: _shop,
      product: _product(id: 'product-2', price: 3000),
      farmerPhone: '0912345678',
      quantity: 1,
    );
    h.fake.onCreateRow = null;
    _seedProduct(h.fake, id: 'product-1', stock: 0);

    await expectLater(
      h.repo.syncPending('farmer-1'),
      throwsA(isA<OrderException>()),
    );
    expect(h.store.readQueue('farmer-1').map((row) => row.id), [first.rowId]);
    final orders = h.fake.rowsOf('shop_orders');
    expect(orders, hasLength(1));
    expect(orders.single['owner_user_id'], 'farmer-1');
    expect(orders.single['item_id'], 'product-2');
    expect(orders.single['order_id'], second.orderId);
    expect(
      h.fake
          .rowsOf('products')
          .firstWhere(
            (row) => row['name'] == 'Fungicide' && row['price'] == 3000,
          )['stock'],
      4,
    );

    _seedProduct(h.fake, id: 'product-1', stock: 5);
    expect(await h.repo.syncPending('farmer-1'), 1);
    expect(h.store.readQueue('farmer-1'), isEmpty);
    expect(h.fake.rowsOf('shop_orders'), hasLength(2));
    final productOne = h.fake
        .rowsOf('products')
        .firstWhere((row) => row['price'] == 5000);
    expect(productOne['stock'], 3);
  });

  test(
    'permission-denied ledger writes fall back and still commit the order',
    () async {
      for (final code in [401, 403]) {
        final h = await _OrderHarness.create();
        h.fake.onCreateRow = (table, rowId, data) {
          if (table == 'inventory_transactions') {
            return AppwriteException('Forbidden', code, 'user_unauthorized');
          }
          return null;
        };

        final placed = await h.repo.placeOrderReceipt(
          userId: 'farmer-1',
          shop: _shop,
          product: _product(),
          location: FarmLocation.fallback,
          farmerPhone: '0912345678',
          quantity: 2,
        );

        expect(placed.queued, isFalse, reason: 'HTTP $code fallback');
        expect(h.fake.updateTransactionCalls.single.commit, isTrue);
        expect(h.fake.updateTransactionCalls.single.rollback, isNull);
        expect(h.fake.rowsOf('shop_orders'), hasLength(1));
        expect(h.fake.rowsOf('inventory_transactions'), isEmpty);
        expect(h.fake.rowsOf('products').single['stock'], 3);
        expect(h.store.readQueue('farmer-1'), isEmpty);
        expect(h.store.readCache('farmer-1').single.id, placed.rowId);
      }
    },
  );

  test('non-permission ledger errors roll back the whole order', () async {
    final h = await _OrderHarness.create();
    h.fake.onCreateRow = (table, rowId, data) {
      if (table == 'inventory_transactions') {
        return AppwriteException('Bad request', 400, 'general_bad_request');
      }
      return null;
    };

    await expectLater(
      h.repo.placeOrderReceipt(
        userId: 'farmer-1',
        shop: _shop,
        product: _product(),
        farmerPhone: '0912345678',
        quantity: 2,
      ),
      throwsA(isA<AppwriteException>()),
    );
    expect(h.fake.updateTransactionCalls.single.rollback, isTrue);
    expect(h.fake.rowsOf('shop_orders'), isEmpty);
    expect(h.fake.rowsOf('inventory_transactions'), isEmpty);
    expect(h.fake.rowsOf('products').single['stock'], 5);
    expect(h.store.readQueue('farmer-1'), isEmpty);
  });

  test(
    'local rate guard blocks the sixth order before touching Appwrite',
    () async {
      var now = DateTime.utc(2026, 12, 27, 10);
      final h = await _OrderHarness.create(clock: () => now);
      for (var i = 0; i < 5; i++) {
        final placed = await h.repo.placeOrderReceipt(
          userId: 'farmer-1',
          shop: _shop,
          product: _product(),
          farmerPhone: '0912345678',
        );
        expect(placed.queued, isFalse);
      }
      final transactionsBefore = h.fake.createTransactionCalls.length;
      final createsBefore = h.fake.createCalls.length;

      await expectLater(
        h.repo.placeOrderReceipt(
          userId: 'farmer-1',
          shop: _shop,
          product: _product(),
          farmerPhone: '0912345678',
        ),
        throwsA(
          isA<OrderException>().having((e) => e.code, 'code', 'rate_limited'),
        ),
      );
      expect(h.fake.createTransactionCalls, hasLength(transactionsBefore));
      expect(h.fake.createCalls, hasLength(createsBefore));

      now = now.add(const Duration(minutes: 1, seconds: 1));
      _seedProduct(h.fake, stock: 5);
      final placed = await h.repo.placeOrderReceipt(
        userId: 'farmer-1',
        shop: _shop,
        product: _product(),
        farmerPhone: '0912345678',
      );
      expect(placed.queued, isFalse);
      expect(h.fake.createTransactionCalls, hasLength(transactionsBefore + 1));
    },
  );

  test(
    'offline checkout stops queueing when the local queue is full',
    () async {
      final h = await _OrderHarness.create(maxQueuedOrders: 1);
      h.fake.onCreateRow = (table, rowId, data) {
        if (table == 'shop_orders') {
          throw const SocketException('offline');
        }
        return null;
      };

      final first = await h.repo.placeOrderReceipt(
        userId: 'farmer-1',
        shop: _shop,
        product: _product(),
        farmerPhone: '0912345678',
      );
      expect(first.queued, isTrue);

      await expectLater(
        h.repo.placeOrderReceipt(
          userId: 'farmer-1',
          shop: _shop,
          product: _product(),
          farmerPhone: '0912345678',
        ),
        throwsA(
          isA<OrderException>().having((e) => e.code, 'code', 'queue_full'),
        ),
      );
      expect(h.store.readQueue('farmer-1'), hasLength(1));
      expect(h.store.readQueue('farmer-1').single.id, first.rowId);
    },
  );

  test(
    'server 429 surfaces as rate_limited instead of queueing offline',
    () async {
      final h = await _OrderHarness.create();
      h.fake.onCreateTransaction = () => AppwriteException(
        'Too many requests',
        429,
        'general_rate_limit_exceeded',
      );

      await expectLater(
        h.repo.placeOrderReceipt(
          userId: 'farmer-1',
          shop: _shop,
          product: _product(),
          farmerPhone: '0912345678',
        ),
        throwsA(
          isA<OrderException>().having((e) => e.code, 'code', 'rate_limited'),
        ),
      );
      expect(h.store.readQueue('farmer-1'), isEmpty);
      expect(h.store.readCache('farmer-1'), isEmpty);
      expect(h.syncRequests, 0);
    },
  );

  test(
    'listForUserPage paginates newest first and caches pages offline',
    () async {
      final h = await _OrderHarness.create();
      for (var i = 0; i < 25; i++) {
        h.fake.seedRow('shop_orders', 'order-${i.toString().padLeft(2, '0')}', {
          'order_id': 'ORD-$i',
          'owner_user_id': 'farmer-1',
          'shop_id': 'shop-1',
          'item_id': 'product-1',
          'quantity': 1,
          'total_mmk': 5000,
          'status': 'pending',
          'created_at': DateTime.utc(
            2026,
            12,
            1,
          ).add(Duration(hours: i)).toIso8601String(),
          'farmer_phone': '0912345678',
        });
      }

      final first = await h.repo.listForUserPage('farmer-1', limit: 20);
      expect(first.rows, hasLength(20));
      expect(first.rows.first.id, 'order-24');
      expect(first.rows.last.id, 'order-05');
      expect(first.hasMore, isTrue);
      expect(first.nextCursor, 'order-05');
      final firstQueries = h.fake.listCalls
          .where((call) => call.tableId == 'shop_orders')
          .first
          .parsedQueries;
      expect(
        firstQueries.any(
          (q) => q['method'] == 'limit' && (q['values'] as List).first == 21,
        ),
        isTrue,
      );
      expect(firstQueries.any((q) => q['method'] == 'cursorAfter'), isFalse);

      final second = await h.repo.listForUserPage(
        'farmer-1',
        limit: 20,
        cursor: first.nextCursor,
      );
      expect(second.rows.map((row) => row.id), [
        'order-04',
        'order-03',
        'order-02',
        'order-01',
        'order-00',
      ]);
      expect(second.hasMore, isFalse);
      expect(second.nextCursor, isNull);
      final secondQueries = h.fake.listCalls
          .where((call) => call.tableId == 'shop_orders')
          .last
          .parsedQueries;
      expect(
        secondQueries.any(
          (q) =>
              q['method'] == 'cursorAfter' &&
              (q['values'] as List).first == 'order-05',
        ),
        isTrue,
      );

      expect(h.store.readCache('farmer-1'), hasLength(25));

      h.fake.onListRows = (table, queries) {
        if (table == 'shop_orders') {
          return AppwriteException('Offline', null, 'network_error');
        }
        return null;
      };
      final offlineFirst = await h.repo.listForUserPage('farmer-1', limit: 20);
      expect(offlineFirst.rows, hasLength(20));
      expect(offlineFirst.rows.first.id, 'order-24');
      expect(offlineFirst.hasMore, isTrue);
      final offlineSecond = await h.repo.listForUserPage(
        'farmer-1',
        limit: 20,
        cursor: offlineFirst.nextCursor,
      );
      expect(offlineSecond.rows, hasLength(5));
      expect(offlineSecond.rows.last.id, 'order-00');
      expect(offlineSecond.hasMore, isFalse);
    },
  );

  test('listForUserPage merges queued rows only into the first page', () async {
    final h = await _OrderHarness.create();
    for (var i = 0; i < 25; i++) {
      h.fake.seedRow('shop_orders', 'order-${i.toString().padLeft(2, '0')}', {
        'order_id': 'ORD-$i',
        'owner_user_id': 'farmer-1',
        'shop_id': 'shop-1',
        'item_id': 'product-1',
        'quantity': 1,
        'total_mmk': 5000,
        'status': 'pending',
        'created_at': DateTime.utc(
          2026,
          12,
          1,
        ).add(Duration(hours: i)).toIso8601String(),
        'farmer_phone': '0912345678',
      });
    }
    final queued = _queuedOrder(
      deterministicRowId('shop_order', 'farmer-1|offline-1'),
      createdAt: '2026-12-25T00:00:00.000Z',
    );
    await h.store.enqueue('farmer-1', queued);
    await h.store.upsertCache('farmer-1', queued);

    final first = await h.repo.listForUserPage('farmer-1', limit: 20);
    expect(first.rows, hasLength(21));
    expect(first.rows.first.id, queued.id);
    expect(first.rows.where((row) => row.queued), hasLength(1));
    expect(first.hasMore, isTrue);
    expect(first.nextCursor, 'order-05');

    final second = await h.repo.listForUserPage(
      'farmer-1',
      limit: 20,
      cursor: first.nextCursor,
    );
    expect(second.rows, hasLength(5));
    expect(second.rows.any((row) => row.id == queued.id), isFalse);
    expect(second.hasMore, isFalse);
  });

  test('offline listForUserPage paginates cached pages and keeps queued rows on page one', () async {
    final h = await _OrderHarness.create();
    await h.store.writeCache('farmer-1', [
      for (var i = 0; i < 15; i++)
        OrderRow(
          id: 'order-${i.toString().padLeft(2, '0')}',
          orderId: 'ORD-$i',
          ownerUserId: 'farmer-1',
          shopId: 'shop-1',
          itemId: 'product-1',
          quantity: 1,
          totalMmk: 5000,
          status: 'pending',
          createdAt: DateTime.utc(
            2026,
            12,
            1,
          ).add(Duration(hours: i)).toIso8601String(),
          farmerPhone: '0912345678',
        ),
    ]);
    final queued = _queuedOrder(
      deterministicRowId('shop_order', 'farmer-1|offline-2'),
      createdAt: '2026-12-25T00:00:00.000Z',
    );
    await h.store.enqueue('farmer-1', queued);
    await h.store.upsertCache('farmer-1', queued);
    h.fake.onListRows = (table, queries) {
      if (table == 'shop_orders') {
        return AppwriteException('Offline', null, 'network_error');
      }
      return null;
    };

    final first = await h.repo.listForUserPage('farmer-1', limit: 10);
    expect(first.rows, hasLength(10));
    expect(first.rows.first.id, queued.id);
    expect(first.hasMore, isTrue);
    expect(first.nextCursor, isNotNull);

    final second = await h.repo.listForUserPage(
      'farmer-1',
      limit: 10,
      cursor: first.nextCursor,
    );
    expect(second.rows, hasLength(6));
    expect(second.rows.any((row) => row.id == queued.id), isFalse);
    expect(second.hasMore, isFalse);
    final allIds = {
      ...first.rows.map((row) => row.id),
      ...second.rows.map((row) => row.id),
    };
    expect(allIds, hasLength(16));
  });

  test('OrderRow reports cancellation eligibility and copies fields', () {
    const base = OrderRow(
      id: 'order-1',
      orderId: 'ORD-1',
      ownerUserId: 'farmer-1',
      shopId: 'shop-1',
      itemId: 'product-1',
      quantity: 2,
      totalMmk: 10000,
      status: 'pending',
      createdAt: '2026-12-24T10:00:00.000Z',
      farmerPhone: '0912345678',
      regionId: 'bago',
      townId: 'taungoo',
      queued: true,
    );
    expect(base.isCancelledStatus, isFalse);
    expect(base.canCancel, isTrue);
    for (final status in ['cancelled', 'canceled', 'rejected', ' Cancelled ']) {
      final row = base.copyWith(status: status);
      expect(row.isCancelledStatus, isTrue, reason: status);
      expect(row.canCancel, isFalse, reason: status);
    }
    for (final status in [
      'confirmed',
      'completed',
      'delivered',
      'fulfilled',
      'unknown',
    ]) {
      final row = base.copyWith(status: status);
      expect(row.isCancelledStatus, isFalse, reason: status);
      expect(row.canCancel, isFalse, reason: status);
    }
    expect(base.copyWith(status: '').canCancel, isTrue);
    expect(base.copyWith(status: ' Pending ').canCancel, isTrue);

    final cancelled = base.copyWith(
      status: 'cancelled',
      queued: false,
      quantity: 3,
      totalMmk: 15000,
    );
    expect(cancelled.id, 'order-1');
    expect(cancelled.orderId, 'ORD-1');
    expect(cancelled.ownerUserId, 'farmer-1');
    expect(cancelled.shopId, 'shop-1');
    expect(cancelled.itemId, 'product-1');
    expect(cancelled.quantity, 3);
    expect(cancelled.totalMmk, 15000);
    expect(cancelled.status, 'cancelled');
    expect(cancelled.createdAt, '2026-12-24T10:00:00.000Z');
    expect(cancelled.farmerPhone, '0912345678');
    expect(cancelled.regionId, 'bago');
    expect(cancelled.townId, 'taungoo');
    expect(cancelled.queued, isFalse);
  });

  test('cancelling an online pending order restores stock, reverses the ledger and updates cache', () async {
    final h = await _OrderHarness.create();
    final seeded = _seedServerOrder(h);
    await h.store.upsertCache('farmer-1', seeded);

    final cancelled = await h.repo.cancelOrder(
      userId: 'farmer-1',
      rowId: 'order-1',
    );

    expect(cancelled.id, 'order-1');
    expect(cancelled.orderId, 'ORD-ORDER-1');
    expect(cancelled.ownerUserId, 'farmer-1');
    expect(cancelled.shopId, 'shop-1');
    expect(cancelled.itemId, 'product-1');
    expect(cancelled.quantity, 2);
    expect(cancelled.totalMmk, 10000);
    expect(cancelled.status, 'cancelled');
    expect(cancelled.queued, isFalse);
    expect(cancelled.farmerPhone, '0912345678');
    expect(cancelled.regionId, 'bago');
    expect(cancelled.townId, 'taungoo');

    expect(h.fake.createTransactionCalls, hasLength(1));
    expect(h.fake.updateTransactionCalls, hasLength(1));
    expect(h.fake.updateTransactionCalls.single.commit, isTrue);
    expect(h.fake.updateTransactionCalls.single.rollback, isNull);
    expect(h.fake.getRowCalls.map((call) => call.tableId), [
      'shop_orders',
      'products',
    ]);
    expect(h.fake.getRowCalls.first.transactionId, 'tx-1');
    expect(h.fake.getRowCalls.last.rowId, 'product-1');
    expect(h.fake.getRowCalls.last.transactionId, 'tx-1');

    final productUpdate = h.fake.updateCalls.singleWhere(
      (call) => call.tableId == 'products',
    );
    expect(productUpdate.rowId, 'product-1');
    expect(productUpdate.data['stock'], 7);
    expect(productUpdate.transactionId, 'tx-1');
    final orderUpdate = h.fake.updateCalls.singleWhere(
      (call) => call.tableId == 'shop_orders',
    );
    expect(orderUpdate.rowId, 'order-1');
    expect(orderUpdate.data['status'], 'cancelled');
    expect(orderUpdate.transactionId, 'tx-1');

    final ledger = h.fake.createCalls
        .where((call) => call.tableId == 'inventory_transactions')
        .single;
    expect(ledger.rowId, deterministicRowId('inventory_tx', 'order-1|cancel'));
    expect(ledger.transactionId, 'tx-1');
    expect(ledger.permissions, isNull);
    expect(ledger.data['shopId'], 'shop-1');
    expect(ledger.data['productId'], 'product-1');
    expect(ledger.data['quantity'], 2);
    expect(ledger.data['reason'], 'Order cancellation');
    expect(ledger.data['actorId'], 'farmer-1');
    expect(ledger.data['orderId'], 'order-1');

    expect(h.fake.rowsOf('products').single['stock'], 7);
    expect(h.fake.rowsOf('shop_orders').single['status'], 'cancelled');
    expect(h.fake.rowsOf('inventory_transactions'), hasLength(1));
    final cached = h.store.readCache('farmer-1').single;
    expect(cached.id, 'order-1');
    expect(cached.status, 'cancelled');
    expect(cached.queued, isFalse);
    expect(h.localChanges, 1);
    expect(h.syncRequests, 0);
  });

  test('cancelling a queued offline order removes it from the queue without network calls', () async {
    final h = await _OrderHarness.create();
    final rowId = deterministicRowId('shop_order', 'farmer-1|queued-cancel');
    final queued = _queuedOrder(rowId);
    await h.store.enqueue('farmer-1', queued);
    await h.store.upsertCache('farmer-1', queued);

    final cancelled = await h.repo.cancelOrder(
      userId: 'farmer-1',
      rowId: rowId,
    );

    expect(cancelled.id, rowId);
    expect(cancelled.orderId, queued.orderId);
    expect(cancelled.ownerUserId, 'farmer-1');
    expect(cancelled.shopId, 'shop-1');
    expect(cancelled.itemId, 'product-1');
    expect(cancelled.quantity, 2);
    expect(cancelled.totalMmk, 10000);
    expect(cancelled.status, 'cancelled');
    expect(cancelled.queued, isFalse);
    expect(cancelled.farmerPhone, '0912345678');
    expect(h.store.readQueue('farmer-1'), isEmpty);
    final cached = h.store.readCache('farmer-1').single;
    expect(cached.id, rowId);
    expect(cached.status, 'cancelled');
    expect(cached.queued, isFalse);
    expect(h.localChanges, 1);
    expect(h.syncRequests, 0);
    expect(h.fake.createTransactionCalls, isEmpty);
    expect(h.fake.getRowCalls, isEmpty);
    expect(h.fake.createCalls, isEmpty);
    expect(h.fake.updateCalls, isEmpty);
    expect(h.fake.updateTransactionCalls, isEmpty);
    expect(h.fake.rowsOf('shop_orders'), isEmpty);
  });

  test(
    'queued cancellation enforces ownership and pending status locally',
    () async {
      final h = await _OrderHarness.create();
      final rowId = deterministicRowId('shop_order', 'farmer-1|queued-check');
      await h.store.writeQueue('farmer-1', [
        _queuedOrder(rowId).copyWith(ownerUserId: 'farmer-2'),
      ]);

      await expectLater(
        h.repo.cancelOrder(userId: 'farmer-1', rowId: rowId),
        throwsA(
          isA<OrderException>().having((e) => e.code, 'code', 'not_owner'),
        ),
      );
      expect(h.store.readQueue('farmer-1'), hasLength(1));
      expect(h.store.readCache('farmer-1'), isEmpty);
      expect(h.localChanges, 0);

      await h.store.writeQueue('farmer-1', [
        _queuedOrder(rowId).copyWith(status: 'confirmed'),
      ]);
      await expectLater(
        h.repo.cancelOrder(userId: 'farmer-1', rowId: rowId),
        throwsA(
          isA<OrderException>().having(
            (e) => e.code,
            'code',
            'not_cancellable',
          ),
        ),
      );
      expect(h.store.readQueue('farmer-1'), hasLength(1));
      expect(h.store.readCache('farmer-1'), isEmpty);
      expect(h.fake.createTransactionCalls, isEmpty);
      expect(h.localChanges, 0);
    },
  );

  test('cancel rejects foreign orders without touching stock', () async {
    final h = await _OrderHarness.create();
    _seedServerOrder(h, ownerUserId: 'farmer-2');

    await expectLater(
      h.repo.cancelOrder(userId: 'farmer-1', rowId: 'order-1'),
      throwsA(isA<OrderException>().having((e) => e.code, 'code', 'not_owner')),
    );
    expect(h.fake.getRowCalls.map((call) => call.tableId), ['shop_orders']);
    expect(h.fake.updateCalls, isEmpty);
    expect(h.fake.createCalls, isEmpty);
    expect(h.fake.rowsOf('products').single['stock'], 5);
    expect(h.fake.rowsOf('shop_orders').single['status'], 'pending');
    expect(h.fake.updateTransactionCalls.single.rollback, isTrue);
    expect(h.fake.updateTransactionCalls.single.commit, isNull);
    expect(h.localChanges, 0);
  });

  test('cancel rejects confirmed, completed, and cancelled orders', () async {
    for (final status in [
      'confirmed',
      'completed',
      'cancelled',
      'canceled',
      'rejected',
    ]) {
      final h = await _OrderHarness.create();
      _seedServerOrder(h, status: status);

      await expectLater(
        h.repo.cancelOrder(userId: 'farmer-1', rowId: 'order-1'),
        throwsA(
          isA<OrderException>().having(
            (e) => e.code,
            'code',
            'not_cancellable',
          ),
        ),
        reason: status,
      );
      expect(h.fake.getRowCalls.map((call) => call.tableId), [
        'shop_orders',
      ], reason: status);
      expect(h.fake.updateCalls, isEmpty, reason: status);
      expect(h.fake.createCalls, isEmpty, reason: status);
      expect(h.fake.rowsOf('products').single['stock'], 5, reason: status);
      expect(
        h.fake.rowsOf('shop_orders').single['status'],
        status,
        reason: status,
      );
      expect(h.fake.updateTransactionCalls.single.rollback, isTrue);
      expect(h.fake.updateTransactionCalls.single.commit, isNull);
      expect(h.localChanges, 0, reason: status);
    }
  });

  test('cancel maps a missing order to not_found and rolls back', () async {
    final h = await _OrderHarness.create();

    await expectLater(
      h.repo.cancelOrder(userId: 'farmer-1', rowId: 'missing-order'),
      throwsA(isA<OrderException>().having((e) => e.code, 'code', 'not_found')),
    );
    expect(h.fake.getRowCalls.map((call) => call.tableId), ['shop_orders']);
    expect(h.fake.updateCalls, isEmpty);
    expect(h.fake.createCalls, isEmpty);
    expect(h.fake.updateTransactionCalls.single.rollback, isTrue);
    expect(h.fake.updateTransactionCalls.single.commit, isNull);
    expect(h.fake.rowsOf('products').single['stock'], 5);
    expect(h.localChanges, 0);
  });

  test(
    'cancellation ledger permission failures still commit stock restoration',
    () async {
      for (final code in [401, 403]) {
        final h = await _OrderHarness.create();
        final seeded = _seedServerOrder(h);
        await h.store.upsertCache('farmer-1', seeded);
        h.fake.onCreateRow = (table, rowId, data) {
          if (table == 'inventory_transactions') {
            return AppwriteException('Forbidden', code, 'user_unauthorized');
          }
          return null;
        };

        final cancelled = await h.repo.cancelOrder(
          userId: 'farmer-1',
          rowId: 'order-1',
        );

        expect(cancelled.status, 'cancelled', reason: 'HTTP $code');
        expect(h.fake.updateTransactionCalls.single.commit, isTrue);
        expect(h.fake.updateTransactionCalls.single.rollback, isNull);
        expect(h.fake.rowsOf('products').single['stock'], 7);
        expect(h.fake.rowsOf('shop_orders').single['status'], 'cancelled');
        expect(h.fake.rowsOf('inventory_transactions'), isEmpty);
        final cached = h.store.readCache('farmer-1').single;
        expect(cached.status, 'cancelled');
        expect(cached.queued, isFalse);
        expect(h.localChanges, 1);
      }
    },
  );

  test('non-permission cancellation ledger errors roll back the whole cancellation', () async {
    final h = await _OrderHarness.create();
    final seeded = _seedServerOrder(h);
    await h.store.upsertCache('farmer-1', seeded);
    h.fake.onCreateRow = (table, rowId, data) {
      if (table == 'inventory_transactions') {
        return AppwriteException('Bad request', 400, 'general_bad_request');
      }
      return null;
    };

    await expectLater(
      h.repo.cancelOrder(userId: 'farmer-1', rowId: 'order-1'),
      throwsA(isA<AppwriteException>()),
    );
    expect(h.fake.updateTransactionCalls.single.rollback, isTrue);
    expect(h.fake.updateTransactionCalls.single.commit, isNull);
    expect(h.fake.rowsOf('products').single['stock'], 5);
    expect(h.fake.rowsOf('shop_orders').single['status'], 'pending');
    expect(h.fake.rowsOf('inventory_transactions'), isEmpty);
    expect(h.store.readCache('farmer-1').single.status, 'pending');
    expect(h.localChanges, 0);
  });

  test(
    'socket failures during cancellation map to offline and roll back',
    () async {
      final onGet = await _OrderHarness.create();
      final seeded = _seedServerOrder(onGet);
      await onGet.store.upsertCache('farmer-1', seeded);
      onGet.fake.onGetRow = (table, rowId) {
        if (table == 'shop_orders') return const SocketException('offline');
        return null;
      };

      await expectLater(
        onGet.repo.cancelOrder(userId: 'farmer-1', rowId: 'order-1'),
        throwsA(isA<OrderException>().having((e) => e.code, 'code', 'offline')),
      );
      expect(onGet.fake.createTransactionCalls, hasLength(1));
      expect(onGet.fake.updateTransactionCalls.single.rollback, isTrue);
      expect(onGet.fake.updateTransactionCalls.single.commit, isNull);
      expect(onGet.fake.updateCalls, isEmpty);
      expect(onGet.fake.createCalls, isEmpty);
      expect(onGet.fake.rowsOf('products').single['stock'], 5);
      expect(onGet.fake.rowsOf('shop_orders').single['status'], 'pending');
      expect(onGet.store.readCache('farmer-1').single.status, 'pending');
      expect(onGet.localChanges, 0);

      final onCreateTx = await _OrderHarness.create();
      _seedServerOrder(onCreateTx);
      onCreateTx.fake.onCreateTransaction = () =>
          const SocketException('offline');

      await expectLater(
        onCreateTx.repo.cancelOrder(userId: 'farmer-1', rowId: 'order-1'),
        throwsA(isA<OrderException>().having((e) => e.code, 'code', 'offline')),
      );
      expect(onCreateTx.fake.createTransactionCalls, hasLength(1));
      expect(onCreateTx.fake.updateTransactionCalls, isEmpty);
      expect(onCreateTx.fake.updateCalls, isEmpty);
      expect(onCreateTx.fake.createCalls, isEmpty);
      expect(onCreateTx.fake.rowsOf('products').single['stock'], 5);
      expect(onCreateTx.fake.rowsOf('shop_orders').single['status'], 'pending');
      expect(onCreateTx.localChanges, 0);
    },
  );

  test('cancel still commits when the product row no longer exists', () async {
    final h = await _OrderHarness.create(seedProduct: false);
    _seedServerOrder(h);

    final cancelled = await h.repo.cancelOrder(
      userId: 'farmer-1',
      rowId: 'order-1',
    );

    expect(cancelled.status, 'cancelled');
    expect(h.fake.getRowCalls.map((call) => call.tableId), [
      'shop_orders',
      'products',
    ]);
    expect(h.fake.updateCalls, hasLength(1));
    expect(h.fake.updateCalls.single.tableId, 'shop_orders');
    expect(h.fake.updateCalls.single.data['status'], 'cancelled');
    expect(h.fake.rowsOf('shop_orders').single['status'], 'cancelled');
    final ledger = h.fake.createCalls
        .where((call) => call.tableId == 'inventory_transactions')
        .single;
    expect(ledger.data['quantity'], 2);
    expect(ledger.data['reason'], 'Order cancellation');
    expect(h.fake.updateTransactionCalls.single.commit, isTrue);
    expect(h.fake.updateTransactionCalls.single.rollback, isNull);
    expect(h.localChanges, 1);
  });

  test(
    'cancel validates user and row ids before opening a transaction',
    () async {
      final h = await _OrderHarness.create();

      await expectLater(
        h.repo.cancelOrder(userId: '  ', rowId: 'order-1'),
        throwsA(
          isA<OrderException>().having((e) => e.code, 'code', 'missing_user'),
        ),
      );
      await expectLater(
        h.repo.cancelOrder(userId: 'farmer-1', rowId: '  '),
        throwsA(
          isA<OrderException>().having((e) => e.code, 'code', 'not_found'),
        ),
      );
      expect(h.fake.createTransactionCalls, isEmpty);
      expect(h.localChanges, 0);
    },
  );
}

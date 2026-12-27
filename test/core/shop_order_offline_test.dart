import 'dart:io';

import 'package:appwrite/appwrite.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:taung_thu_meit_swe/core/services/disease/disease_data_service.dart';
import 'package:taung_thu_meit_swe/core/services/location/myanmar_locations.dart';
import 'package:taung_thu_meit_swe/core/services/shops/shop_order_local_store.dart';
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

  static Future<_OrderHarness> create({bool seedProduct = true}) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final fake = FakeTablesDB();
    if (seedProduct) _seedProduct(fake);
    final store = ShopOrderLocalStore(prefs: prefs);
    late _OrderHarness harness;
    harness = _OrderHarness(
      prefs: prefs,
      store: store,
      fake: fake,
      repo: ShopOrderRepository(
        fake,
        localStore: store,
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
    expect(h.fake.createCalls, hasLength(1));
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
}

import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:appwrite/models.dart' as models;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:taung_thu_meit_swe/core/i18n/locale_controller.dart';
import 'package:taung_thu_meit_swe/core/services/auth/session_provider.dart';
import 'package:taung_thu_meit_swe/core/services/ai/disease_detector.dart';
import 'package:taung_thu_meit_swe/core/services/disease/scan_history.dart';
import 'package:taung_thu_meit_swe/core/services/disease/scan_sync_service.dart';
import 'package:taung_thu_meit_swe/core/services/shops/shop_order_local_store.dart';
import 'package:taung_thu_meit_swe/core/services/shops/shop_order_repository.dart';
import 'package:taung_thu_meit_swe/core/services/sync/farmer_cloud_sync_service.dart';
import 'package:taung_thu_meit_swe/core/services/sync/pending_sync_provider.dart';
import 'package:taung_thu_meit_swe/core/services/sync/sync_hooks.dart';
import 'package:taung_thu_meit_swe/core/services/sync/sync_provider.dart';
import 'package:taung_thu_meit_swe/features/market/market_backend.dart';
import 'package:taung_thu_meit_swe/features/market/market_local_store.dart';
import 'package:taung_thu_meit_swe/features/market/market_repository.dart';

import '../helpers/fake_tables_db.dart';

class _FixedUserNotifier extends CurrentUserIdNotifier {
  _FixedUserNotifier(this.userId);
  final String userId;

  @override
  String build() => userId;
}

class _FakeCloudSync implements FarmerCloudSyncService {
  final profileCalls = <String>[];
  final nowCalls = <String>[];
  final restoreCalls = <String>[];
  final pullCalls = <String>[];

  int syncNowResult = 1;
  Object? syncNowError;
  Object? syncProfileError;
  Completer<void>? blockSyncNow;
  int _active = 0;
  int maxActive = 0;

  @override
  Future<void> syncProfile(String userId) async {
    if (syncProfileError != null) throw syncProfileError!;
    profileCalls.add(userId);
  }

  @override
  Future<int> syncNow(String userId) async {
    nowCalls.add(userId);
    _active++;
    if (_active > maxActive) maxActive = _active;
    try {
      final block = blockSyncNow;
      if (block != null) await block.future;
      if (syncNowError != null) throw syncNowError!;
      return syncNowResult;
    } finally {
      _active--;
    }
  }

  @override
  Future<bool> restoreFromCloud(String userId) async {
    restoreCalls.add(userId);
    return true;
  }

  @override
  Future<int> pullObservations(String userId) async {
    pullCalls.add(userId);
    return 0;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeScanSync extends ScanSyncService {
  _FakeScanSync() : super(tablesDb: FakeTablesDB());

  final calls = <String>[];
  int result = 0;
  Object? error;

  @override
  Future<int> syncPending(String userId) async {
    calls.add(userId);
    if (error != null) throw error!;
    return result;
  }
}

class _CoordinatorMarketBackend implements MarketBackend {
  final createCalls = <String>[];

  @override
  String? get sessionUserId => 'session-1';

  @override
  Future<String> ensureSession() async => 'session-1';

  @override
  Future<List<models.Row>> list() async => const <models.Row>[];

  @override
  Future<MarketPage> listPage({String? cursor, int limit = 12}) async {
    return const MarketPage(rows: [], hasMore: false, nextCursor: null);
  }

  @override
  Future<Uint8List> photo(String id) async => throw UnimplementedError();

  @override
  Future<models.Row> createListing({
    required String rowId,
    required String photoId,
    required Map<String, dynamic> data,
    required Uint8List bytes,
    required String extension,
    String? ownerUserId,
  }) async {
    createCalls.add(rowId);
    final now = DateTime.now().toUtc().toIso8601String();
    return models.Row.fromMap({
      r'$id': rowId,
      r'$sequence': rowId,
      r'$tableId': 'produce_listings',
      r'$databaseId': 'agrilink',
      r'$createdAt': now,
      r'$updatedAt': now,
      r'$permissions': const <String>[],
      'data': Map<String, dynamic>.from(data),
    });
  }

  @override
  Future<models.Row> updateListing({
    required String rowId,
    required Map<String, dynamic> data,
    Uint8List? bytes,
    String? extension,
    String? newPhotoId,
    String? oldPhotoId,
    String? ownerUserId,
  }) async {
    throw UnimplementedError();
  }

  @override
  Future<void> deleteListing({required String rowId, String? photoId}) async {
    throw UnimplementedError();
  }
}

class _Env {
  _Env({
    required this.prefs,
    required this.container,
    required this.cloud,
    required this.scan,
    required this.marketBackend,
    required this.marketStore,
    required this.marketRepo,
    required this.orderFake,
    required this.orderStore,
    required this.orderRepo,
    required this.history,
    required this.scanRoot,
    required this.sourceFile,
    required this.photoDir,
  });

  final SharedPreferences prefs;
  final ProviderContainer container;
  final _FakeCloudSync cloud;
  final _FakeScanSync scan;
  final _CoordinatorMarketBackend marketBackend;
  final MarketLocalStore marketStore;
  final MarketRepository marketRepo;
  final FakeTablesDB orderFake;
  final ShopOrderLocalStore orderStore;
  final ShopOrderRepository orderRepo;
  final ScanHistory history;
  final Directory scanRoot;
  final File sourceFile;
  final Directory photoDir;

  OfflineSyncCoordinator get coordinator =>
      container.read(syncCoordinatorProvider);

  bool _disposed = false;

  Future<void> dispose() async {
    if (_disposed) return;
    _disposed = true;
    container.dispose();
    if (await photoDir.exists()) await photoDir.delete(recursive: true);
    if (await scanRoot.exists()) await scanRoot.delete(recursive: true);
  }
}

Future<_Env> _createEnv({String userId = 'farmer-1'}) async {
  SharedPreferences.setMockInitialValues({kUserIdPrefsKey: userId});
  final prefs = await SharedPreferences.getInstance();
  final photoDir = await Directory.systemTemp.createTemp('sync_market_');
  final scanRoot = await Directory.systemTemp.createTemp('sync_scans_');
  final sourceFile = File('${scanRoot.path}/source.jpg');
  await sourceFile.writeAsBytes(const [1, 2, 3]);

  final marketBackend = _CoordinatorMarketBackend();
  final marketStore = MarketLocalStore(prefs: prefs, photoDir: photoDir);
  final marketRepo = MarketRepository(
    currentUserId: userId,
    localStore: marketStore,
    backend: marketBackend,
  );

  final orderFake = FakeTablesDB();
  orderFake.seedRow('products', 'product-1', {
    'name': 'Fungicide',
    'price': 5000,
    'stock': 5,
    'available': true,
    'status': 'active',
    'approvalStatus': 'approved',
    'shopId': 'shop-1',
  });
  final orderStore = ShopOrderLocalStore(prefs: prefs);
  final orderRepo = ShopOrderRepository(orderFake, localStore: orderStore);
  final cloud = _FakeCloudSync();
  final scan = _FakeScanSync();
  final history = ScanHistory(root: scanRoot);

  final container = ProviderContainer(
    overrides: [
      sharedPreferencesProvider.overrideWithValue(prefs),
      currentUserIdProvider.overrideWith(() => _FixedUserNotifier(userId)),
      farmerCloudSyncServiceProvider.overrideWithValue(cloud),
      scanSyncServiceProvider.overrideWithValue(scan),
      marketProvider.overrideWithValue(marketRepo),
      shopOrderRepositoryProvider.overrideWithValue(orderRepo),
      scanHistoryProvider.overrideWithValue(history),
    ],
  );
  final env = _Env(
    prefs: prefs,
    container: container,
    cloud: cloud,
    scan: scan,
    marketBackend: marketBackend,
    marketStore: marketStore,
    marketRepo: marketRepo,
    orderFake: orderFake,
    orderStore: orderStore,
    orderRepo: orderRepo,
    history: history,
    scanRoot: scanRoot,
    sourceFile: sourceFile,
    photoDir: photoDir,
  );
  addTearDown(env.dispose);
  return env;
}

Future<void> _flush() async {
  await Future<void>.delayed(const Duration(milliseconds: 50));
}

Future<void> _queueMarketCreate(MarketLocalStore store) async {
  await store.writePhoto('market-1', Uint8List.fromList([9, 8, 7]));
  await store.upsertPending(
    const MarketPendingOp(
      kind: 'create',
      id: 'market-1',
      owner: 'farmer-1',
      data: {'product': 'Rice', 'owner_user_id': 'farmer-1'},
      photoId: 'market-1',
      extension: 'jpg',
      createdAt: '2026-12-24T10:00:00.000Z',
      updatedAt: '2026-12-24T10:00:00.000Z',
    ),
  );
}

Future<OrderRow> _queueOrder(ShopOrderLocalStore store) async {
  final row = OrderRow(
    id: deterministicRowId('shop_order', 'farmer-1|queued'),
    orderId: 'ORD-QUEUED-1',
    ownerUserId: 'farmer-1',
    shopId: 'shop-1',
    itemId: 'product-1',
    quantity: 1,
    totalMmk: 5000,
    status: 'pending',
    createdAt: '2026-12-24T10:00:00.000Z',
    farmerPhone: '0912345678',
    regionId: 'bago',
    townId: 'taungoo',
    queued: true,
  );
  await store.enqueue('farmer-1', row);
  return row;
}

void main() {
  test('pre-start requests are held and flushed by markStarted, clearing profile dirty', () async {
    final env = await _createEnv();
    await setProfileSyncDirty(env.prefs, true);
    expect(isProfileSyncDirty(env.prefs), isTrue);
    final coordinator = env.coordinator;
    expect(env.container.read(syncRevisionProvider), 0);

    coordinator.handleRequest(const SyncRequest(profile: true));
    coordinator.handleRequest(const SyncRequest(scans: true));
    coordinator.handleRequest(const SyncRequest(profile: true));
    await _flush();

    expect(env.cloud.profileCalls, isEmpty);
    expect(env.cloud.nowCalls, isEmpty);
    expect(env.scan.calls, isEmpty);
    expect(isProfileSyncDirty(env.prefs), isTrue);

    await coordinator.markStarted();

    expect(env.cloud.profileCalls, ['farmer-1']);
    expect(env.cloud.nowCalls, isEmpty);
    expect(env.scan.calls, ['farmer-1']);
    expect(isProfileSyncDirty(env.prefs), isFalse);
    expect(env.container.read(syncRevisionProvider), greaterThan(0));
  });

  test(
    'onResume is ignored before startup and syncs everything after markStarted',
    () async {
      final env = await _createEnv();
      final coordinator = env.coordinator;

      coordinator.onResume();
      coordinator.handleRequest(SyncRequest.all);
      await _flush();
      expect(env.cloud.nowCalls, isEmpty);

      await coordinator.markStarted();
      expect(env.cloud.nowCalls, ['farmer-1']);

      coordinator.onResume();
      await _flush();
      expect(env.cloud.nowCalls, ['farmer-1', 'farmer-1']);
    },
  );

  test(
    'manual syncAllNow runs before markStarted and returns the pushed count',
    () async {
      final env = await _createEnv();
      env.cloud.syncNowResult = 7;
      final coordinator = env.coordinator;
      expect(env.container.read(syncRevisionProvider), 0);

      final count = await coordinator.syncAllNow();

      expect(count, 7);
      expect(env.cloud.nowCalls, ['farmer-1']);
      expect(env.container.read(syncRevisionProvider), greaterThan(0));

      await coordinator.markStarted();
      expect(env.cloud.nowCalls, hasLength(1));
    },
  );

  test(
    'guest identity is rejected for manual sync and surfaces AsyncError',
    () async {
      final env = await _createEnv(userId: kFallbackGuestUserId);
      final coordinator = env.coordinator;

      await expectLater(
        coordinator.syncAllNow(),
        throwsA(
          isA<StateError>().having(
            (error) => error.message,
            'message',
            'No farmer identity set up. Please restart the app.',
          ),
        ),
      );
      expect(env.cloud.nowCalls, isEmpty);

      final subscription = env.container.listen(
        syncActionControllerProvider,
        (_, _) {},
      );
      addTearDown(subscription.close);
      await env.container.read(syncActionControllerProvider.future);
      final result = await env.container
          .read(syncActionControllerProvider.notifier)
          .syncNow();
      expect(result, 0);
      expect(env.container.read(syncActionControllerProvider).hasError, isTrue);
      expect(
        env.container.read(syncActionControllerProvider).error,
        isA<StateError>(),
      );
      expect(env.cloud.nowCalls, isEmpty);
    },
  );

  test('granular requests sync profile, scans, market and orders', () async {
    final env = await _createEnv();
    await setProfileSyncDirty(env.prefs, true);
    await _queueMarketCreate(env.marketStore);
    await _queueOrder(env.orderStore);
    env.scan.result = 2;
    final coordinator = env.coordinator;
    await coordinator.markStarted();

    coordinator.handleRequest(
      const SyncRequest(profile: true, scans: true, market: true, orders: true),
    );
    await _flush();

    expect(env.cloud.profileCalls, ['farmer-1']);
    expect(env.cloud.nowCalls, isEmpty);
    expect(env.scan.calls, ['farmer-1']);
    expect(env.marketBackend.createCalls, ['market-1']);
    expect(env.marketStore.readPending(), isEmpty);
    expect(env.orderStore.readQueue('farmer-1'), isEmpty);
    expect(env.orderFake.rowsOf('shop_orders'), hasLength(1));
    expect(isProfileSyncDirty(env.prefs), isFalse);
    expect(env.container.read(syncRevisionProvider), greaterThan(0));
  });

  test(
    'a failing granular step stays pending and does not block the others',
    () async {
      final env = await _createEnv();
      await setProfileSyncDirty(env.prefs, true);
      await _queueMarketCreate(env.marketStore);
      await _queueOrder(env.orderStore);
      env.cloud.syncProfileError = StateError('profile offline');
      env.scan.error = StateError('scan offline');
      final coordinator = env.coordinator;
      await coordinator.markStarted();

      coordinator.handleRequest(
        const SyncRequest(
          profile: true,
          scans: true,
          market: true,
          orders: true,
        ),
      );
      await _flush();

      expect(env.cloud.profileCalls, isEmpty);
      expect(env.scan.calls, ['farmer-1']);
      expect(isProfileSyncDirty(env.prefs), isTrue);
      expect(env.marketBackend.createCalls, ['market-1']);
      expect(env.marketStore.readPending(), isEmpty);
      expect(env.orderStore.readQueue('farmer-1'), isEmpty);
      expect(env.orderFake.rowsOf('shop_orders'), hasLength(1));

      env.cloud.syncProfileError = null;
      env.scan.error = null;
      coordinator.handleRequest(const SyncRequest(profile: true));
      await _flush();
      expect(env.cloud.profileCalls, ['farmer-1']);
      expect(isProfileSyncDirty(env.prefs), isFalse);
    },
  );

  test(
    'manual sync errors reach the caller and later retries succeed',
    () async {
      final env = await _createEnv();
      env.cloud.syncNowError = StateError('offline');
      final coordinator = env.coordinator;

      await expectLater(coordinator.syncAllNow(), throwsA(isA<StateError>()));
      expect(env.cloud.nowCalls, ['farmer-1']);
      expect(env.container.read(syncRevisionProvider), greaterThan(0));

      env.cloud.syncNowError = null;
      env.cloud.syncNowResult = 3;
      expect(await coordinator.syncAllNow(), 3);
      expect(env.cloud.nowCalls, ['farmer-1', 'farmer-1']);
    },
  );

  test(
    'concurrent manual syncs are serialized and share no overlapping work',
    () async {
      final env = await _createEnv();
      env.cloud.syncNowResult = 4;
      final block = Completer<void>();
      env.cloud.blockSyncNow = block;
      final coordinator = env.coordinator;

      final first = coordinator.syncAllNow();
      await _flush();
      expect(env.cloud.nowCalls, ['farmer-1']);
      final second = coordinator.syncAllNow();
      await _flush();
      expect(env.cloud.nowCalls, ['farmer-1']);
      expect(env.cloud.maxActive, 1);

      block.complete();
      expect(await Future.wait([first, second]), [4, 4]);
      expect(env.cloud.nowCalls, ['farmer-1', 'farmer-1']);
      expect(env.cloud.maxActive, 1);
    },
  );

  test('extra pending count includes dirty profile, market, orders and pending scans', () async {
    final env = await _createEnv();
    await setProfileSyncDirty(env.prefs, true);
    await _queueMarketCreate(env.marketStore);
    final order = await _queueOrder(env.orderStore);
    final meta = await env.history.save(
      'farmer-1',
      DiseaseDetection(
        plant: 'Paddy',
        isHealthy: false,
        disease: 'Blast',
        confidence: 0.9,
        symptoms: const [],
        treatment: 'Treat',
        prevention: 'Prevent',
        medications: const [],
        model: 'test',
        rawResponse: '',
        createdAt: DateTime.utc(2026, 12, 24, 9),
      ),
      env.sourceFile,
    );

    expect(await env.container.read(extraPendingSyncCountProvider.future), 4);

    await setProfileSyncDirty(env.prefs, false);
    await env.marketStore.removePending('market-1');
    await env.orderStore.removeQueued('farmer-1', order.id);
    await env.history.markSynced(
      'farmer-1',
      meta.localKey,
      remoteId: 'remote-scan-1',
    );
    env.container.read(syncRevisionProvider.notifier).bump();

    expect(await env.container.read(extraPendingSyncCountProvider.future), 0);
  });

  test('disposing the coordinator releases waiting manual syncs', () async {
    final env = await _createEnv();
    final block = Completer<void>();
    env.cloud.blockSyncNow = block;
    final coordinator = env.coordinator;

    final result = coordinator.syncAllNow();
    await _flush();
    expect(env.cloud.nowCalls, ['farmer-1']);

    await env.dispose();
    expect(await result, 0);
    block.complete();
    await _flush();
    expect(env.cloud.nowCalls, hasLength(1));
  });
}

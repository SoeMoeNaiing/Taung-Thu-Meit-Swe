import 'dart:io';
import 'dart:typed_data';

import 'package:appwrite/appwrite.dart';
import 'package:appwrite/models.dart' as models;
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:taung_thu_meit_swe/features/market/market_backend.dart';
import 'package:taung_thu_meit_swe/features/market/market_local_store.dart';
import 'package:taung_thu_meit_swe/features/market/market_repository.dart';

models.Row _makeRow(
  String id,
  Map<String, dynamic> data, {
  models.Row? existing,
}) {
  final now = DateTime.now().toUtc().toIso8601String();
  return models.Row.fromMap({
    r'$id': id,
    r'$sequence': id,
    r'$tableId': 'produce_listings',
    r'$databaseId': 'agrilink',
    r'$createdAt': existing?.$createdAt ?? now,
    r'$updatedAt': now,
    r'$permissions': existing?.$permissions ?? const <String>[],
    'data': Map<String, dynamic>.from(data),
  });
}

class _CreateCall {
  const _CreateCall({
    required this.rowId,
    required this.photoId,
    required this.data,
    required this.bytes,
    required this.extension,
    required this.ownerUserId,
  });

  final String rowId;
  final String photoId;
  final Map<String, dynamic> data;
  final Uint8List bytes;
  final String extension;
  final String? ownerUserId;
}

class _UpdateCall {
  const _UpdateCall({
    required this.rowId,
    required this.data,
    required this.bytes,
    required this.extension,
    required this.newPhotoId,
    required this.oldPhotoId,
    required this.ownerUserId,
  });

  final String rowId;
  final Map<String, dynamic> data;
  final Uint8List? bytes;
  final String? extension;
  final String? newPhotoId;
  final String? oldPhotoId;
  final String? ownerUserId;
}

class _DeleteCall {
  const _DeleteCall({required this.rowId, required this.photoId});
  final String rowId;
  final String? photoId;
}

class _PageCall {
  const _PageCall({required this.cursor, required this.limit});
  final String? cursor;
  final int limit;
}

class _FakeMarketBackend implements MarketBackend {
  bool online = true;
  Object? listError;
  Object? listPageError;
  Object? photoError;
  Object? createError;
  Object? updateError;
  Object? deleteError;

  final Map<String, models.Row> rows = {};
  final List<String> _order = [];
  final Map<String, Uint8List> photos = {};
  final List<_CreateCall> createCalls = [];
  final List<_UpdateCall> updateCalls = [];
  final List<_DeleteCall> deleteCalls = [];
  final List<_PageCall> pageCalls = [];
  int photoCalls = 0;
  int ensureSessionCalls = 0;

  void seedRow(models.Row row, {Uint8List? photoBytes}) {
    if (!rows.containsKey(row.$id)) _order.add(row.$id);
    rows[row.$id] = row;
    final photoId = row.data['photo_id'];
    if (photoBytes != null && photoId is String) {
      photos[photoId] = photoBytes;
    }
  }

  void _ensureOnline() {
    if (!online) throw const SocketException('offline');
  }

  void _throwIf(Object? error) {
    if (error != null) throw error;
  }

  List<models.Row> get _orderedRows =>
      _order.map((id) => rows[id]!).toList(growable: false);

  @override
  String? get sessionUserId => 'session-1';

  @override
  Future<String> ensureSession() async {
    ensureSessionCalls++;
    _ensureOnline();
    return 'session-1';
  }

  @override
  Future<List<models.Row>> list() async {
    _ensureOnline();
    _throwIf(listError);
    return _orderedRows;
  }

  @override
  Future<MarketPage> listPage({String? cursor, int limit = 12}) async {
    _ensureOnline();
    _throwIf(listPageError);
    pageCalls.add(_PageCall(cursor: cursor, limit: limit));
    final ordered = _orderedRows;
    var start = 0;
    if (cursor != null && cursor.isNotEmpty) {
      final index = ordered.indexWhere((row) => row.$id == cursor);
      if (index < 0) {
        return const MarketPage(rows: [], hasMore: false, nextCursor: null);
      }
      start = index + 1;
    }
    final slice = ordered.skip(start).take(limit + 1).toList();
    final hasMore = slice.length > limit;
    final page = hasMore ? slice.take(limit).toList() : slice;
    return MarketPage(
      rows: page,
      hasMore: hasMore,
      nextCursor: page.isEmpty ? null : page.last.$id,
    );
  }

  @override
  Future<Uint8List> photo(String id) async {
    photoCalls++;
    _ensureOnline();
    _throwIf(photoError);
    final bytes = photos[id];
    if (bytes == null) throw StateError('Missing photo $id');
    return bytes;
  }

  @override
  Future<models.Row> createListing({
    required String rowId,
    required String photoId,
    required Map<String, dynamic> data,
    required Uint8List bytes,
    required String extension,
    String? ownerUserId,
  }) async {
    _ensureOnline();
    createCalls.add(
      _CreateCall(
        rowId: rowId,
        photoId: photoId,
        data: Map<String, dynamic>.from(data),
        bytes: Uint8List.fromList(bytes),
        extension: extension,
        ownerUserId: ownerUserId,
      ),
    );
    _throwIf(createError);
    final merged = <String, dynamic>{
      ...data,
      if (ownerUserId != null && ownerUserId.trim().isNotEmpty)
        'owner_user_id': ownerUserId.trim(),
    };
    final row = _makeRow(rowId, merged);
    if (!rows.containsKey(rowId)) _order.insert(0, rowId);
    rows[rowId] = row;
    photos[photoId] = Uint8List.fromList(bytes);
    return row;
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
    _ensureOnline();
    updateCalls.add(
      _UpdateCall(
        rowId: rowId,
        data: Map<String, dynamic>.from(data),
        bytes: bytes == null ? null : Uint8List.fromList(bytes),
        extension: extension,
        newPhotoId: newPhotoId,
        oldPhotoId: oldPhotoId,
        ownerUserId: ownerUserId,
      ),
    );
    _throwIf(updateError);
    final existing = rows[rowId];
    if (existing == null) {
      throw AppwriteException('Row not found.', 404, 'row_not_found');
    }
    final merged = <String, dynamic>{
      ...existing.data,
      ...data,
      if (ownerUserId != null && ownerUserId.trim().isNotEmpty)
        'owner_user_id': ownerUserId.trim(),
    };
    if (bytes != null && newPhotoId != null && newPhotoId.isNotEmpty) {
      merged['photo_id'] = newPhotoId;
      photos[newPhotoId] = Uint8List.fromList(bytes);
    }
    final row = _makeRow(rowId, merged, existing: existing);
    rows[rowId] = row;
    if (oldPhotoId != null &&
        oldPhotoId.isNotEmpty &&
        oldPhotoId != newPhotoId) {
      photos.remove(oldPhotoId);
    }
    return row;
  }

  @override
  Future<void> deleteListing({required String rowId, String? photoId}) async {
    _ensureOnline();
    deleteCalls.add(_DeleteCall(rowId: rowId, photoId: photoId));
    _throwIf(deleteError);
    if (rows.remove(rowId) != null) {
      _order.remove(rowId);
    }
    if (photoId != null && photoId.isNotEmpty) {
      photos.remove(photoId);
    }
  }
}

class _Harness {
  final SharedPreferences prefs;
  final Directory photoDir;
  final _FakeMarketBackend backend;
  final MarketLocalStore store;
  final MarketRepository repo;
  final List<String> localChanges;
  final List<String> syncRequests;

  static Future<_Harness> create({
    DateTime Function()? clock,
    int? maxPerMinute,
    int? maxPerHour,
    int? maxQueuedListings,
  }) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final photoDir = await Directory.systemTemp.createTemp('market_photos_');
    final backend = _FakeMarketBackend();
    final store = MarketLocalStore(prefs: prefs, photoDir: photoDir);
    final guard = MarketListingRateGuard(
      prefs: prefs,
      clock: clock,
      maxPerMinute: maxPerMinute ?? MarketListingRateGuard.defaultMaxPerMinute,
      maxPerHour: maxPerHour ?? MarketListingRateGuard.defaultMaxPerHour,
      maxQueuedListings:
          maxQueuedListings ?? MarketListingRateGuard.defaultMaxQueuedListings,
    );
    return _Harness._(
      prefs: prefs,
      photoDir: photoDir,
      backend: backend,
      store: store,
      rateGuard: guard,
      localChanges: <String>[],
      syncRequests: <String>[],
    );
  }

  _Harness._({
    required this.prefs,
    required this.photoDir,
    required this.backend,
    required this.store,
    required MarketListingRateGuard rateGuard,
    required this.localChanges,
    required this.syncRequests,
  }) : repo = MarketRepository(
         currentUserId: 'farmer-1',
         localStore: store,
         backend: backend,
         rateGuard: rateGuard,
         onLocalChange: () => localChanges.add('change'),
         onSyncRequested: () => syncRequests.add('sync'),
       );

  Future<void> dispose() async {
    if (await photoDir.exists()) await photoDir.delete(recursive: true);
  }
}

Future<_Harness> _createHarness({
  DateTime Function()? clock,
  int? maxPerMinute,
  int? maxPerHour,
  int? maxQueuedListings,
}) => _Harness.create(
  clock: clock,
  maxPerMinute: maxPerMinute,
  maxPerHour: maxPerHour,
  maxQueuedListings: maxQueuedListings,
);

MarketPendingOp _pendingCreate(
  String id,
  String createdAt, {
  String product = 'Rice',
}) {
  return MarketPendingOp(
    kind: 'create',
    id: id,
    owner: 'farmer-1',
    data: {'product': product, 'owner_user_id': 'farmer-1'},
    photoId: id,
    extension: 'jpg',
    createdAt: createdAt,
    updatedAt: createdAt,
  );
}

void main() {
  test(
    'offline create saves photo and pending op, lists locally, then syncs once',
    () async {
      final h = await _createHarness();
      addTearDown(h.dispose);
      h.backend.online = false;
      final bytes = Uint8List.fromList([1, 2, 3, 4]);

      await h.repo.save(bytes, 'jpg', {'product': 'Rice'}, existing: null);

      final pending = h.store.readPending();
      expect(pending, hasLength(1));
      final op = pending.single;
      expect(op.kind, 'create');
      expect(op.owner, 'farmer-1');
      expect(op.photoId, isNotNull);
      expect(op.data['product'], 'Rice');
      expect(await h.store.readPhoto(op.photoId!), bytes);
      expect(h.syncRequests, hasLength(1));
      expect(h.localChanges, isNotEmpty);

      final offlineRows = await h.repo.list();
      expect(offlineRows, hasLength(1));
      final localRow = offlineRows.single;
      expect(localRow.$id, op.id);
      expect(localRow.data['product'], 'Rice');
      expect(localRow.data['_pending'], isTrue);
      expect(h.repo.owns(localRow), isTrue);
      expect(await h.repo.photo(localRow.$id), bytes);
      expect(h.backend.photoCalls, 0);

      h.backend.online = true;
      expect(await h.repo.syncPending(), 1);
      expect(h.backend.createCalls, hasLength(1));
      final call = h.backend.createCalls.single;
      expect(call.rowId, op.id);
      expect(call.photoId, op.photoId);
      expect(call.extension, 'jpg');
      expect(call.ownerUserId, 'farmer-1');
      expect(call.data['product'], 'Rice');
      expect(call.data.containsKey('_pending'), isFalse);
      expect(call.bytes, bytes);
      expect(h.backend.rows.keys, [op.id]);

      expect(h.store.readPending(), isEmpty);
      final cached = h.store.readCache();
      expect(cached, hasLength(1));
      expect(cached.single.$id, op.id);
      expect(cached.single.data['product'], 'Rice');
      expect(cached.single.data.containsKey('_pending'), isFalse);
      expect(await h.store.readPhoto(op.photoId!), bytes);

      expect(await h.repo.syncPending(), 0);
      expect(h.backend.createCalls, hasLength(1));
    },
  );

  test('offline edits of a pending create collapse into one create with newest photo', () async {
    final h = await _createHarness();
    addTearDown(h.dispose);
    h.backend.online = false;
    final firstBytes = Uint8List.fromList([1, 2, 3]);
    final secondBytes = Uint8List.fromList([4, 5, 6, 7]);

    await h.repo.save(firstBytes, 'jpg', {'product': 'Rice'}, existing: null);
    final firstOp = h.store.readPending().single;
    final pendingRow = (await h.repo.list()).single;

    await h.repo.save(secondBytes, 'png', {
      'product': 'Jasmine',
    }, existing: pendingRow);

    final pending = h.store.readPending();
    expect(pending, hasLength(1));
    final op = pending.single;
    expect(op.kind, 'create');
    expect(op.id, firstOp.id);
    expect(op.extension, 'png');
    expect(op.data['product'], 'Jasmine');
    expect(op.data['owner_user_id'], 'farmer-1');
    final nextPhotoId = op.photoId!;
    expect(nextPhotoId, isNot(firstOp.photoId));
    expect(op.data['photo_id'], nextPhotoId);
    expect(await h.store.readPhoto(firstOp.photoId!), isNull);
    expect(await h.store.readPhoto(nextPhotoId), secondBytes);

    h.backend.online = true;
    expect(await h.repo.syncPending(), 1);
    expect(h.backend.createCalls, hasLength(1));
    final call = h.backend.createCalls.single;
    expect(call.rowId, firstOp.id);
    expect(call.photoId, nextPhotoId);
    expect(call.extension, 'png');
    expect(call.data['product'], 'Jasmine');
    expect(call.data['photo_id'], nextPhotoId);
    expect(call.bytes, secondBytes);
    expect(h.store.readPending(), isEmpty);
    final cached = h.store.readCache().single;
    expect(cached.data['product'], 'Jasmine');
    expect(cached.data['photo_id'], nextPhotoId);
    expect(cached.data.containsKey('_pending'), isFalse);
  });

  test('offline edits of a server listing collapse into one update and keep old photo until sync', () async {
    final h = await _createHarness();
    addTearDown(h.dispose);
    h.backend.seedRow(
      _makeRow('listing-1', {
        'owner_user_id': 'farmer-1',
        'product': 'Rice',
        'photo_id': 'photo-1',
      }),
      photoBytes: Uint8List.fromList([9]),
    );
    final serverRow = (await h.repo.list()).single;
    expect(h.store.readCache(), hasLength(1));

    h.backend.online = false;
    final editBytes = Uint8List.fromList([2, 2]);
    final nextBytes = Uint8List.fromList([3, 3, 3]);
    await h.repo.save(editBytes, 'jpg', {
      'product': 'Jasmine',
    }, existing: serverRow);
    final firstOp = h.store.readPending().single;
    final firstPhotoId = firstOp.photoId!;
    expect(firstOp.kind, 'update');
    expect(firstOp.oldPhotoId, 'photo-1');
    expect(firstOp.data['photo_id'], firstPhotoId);
    expect(await h.store.readPhoto(firstPhotoId), editBytes);

    final pendingRow = (await h.repo.list()).single;
    await h.repo.save(nextBytes, 'png', {
      'product': 'Premium',
    }, existing: pendingRow);
    expect(h.store.readPending(), hasLength(1));
    final secondOp = h.store.readPending().single;
    expect(secondOp.kind, 'update');
    expect(secondOp.id, 'listing-1');
    expect(secondOp.extension, 'png');
    expect(secondOp.oldPhotoId, 'photo-1');
    final secondPhotoId = secondOp.photoId!;
    expect(secondPhotoId, isNot(firstPhotoId));
    expect(secondOp.data['product'], 'Premium');
    expect(secondOp.data['photo_id'], secondPhotoId);
    expect(await h.store.readPhoto(firstPhotoId), isNull);
    expect(await h.store.readPhoto(secondPhotoId), nextBytes);

    h.backend.online = true;
    expect(await h.repo.syncPending(), 1);
    expect(h.backend.updateCalls, hasLength(1));
    final call = h.backend.updateCalls.single;
    expect(call.rowId, 'listing-1');
    expect(call.data['product'], 'Premium');
    expect(call.data['photo_id'], secondPhotoId);
    expect(call.bytes, nextBytes);
    expect(call.extension, 'png');
    expect(call.newPhotoId, secondPhotoId);
    expect(call.oldPhotoId, 'photo-1');
    expect(call.ownerUserId, 'farmer-1');
    expect(h.store.readPending(), isEmpty);
    final cached = h.store.readCache().single;
    expect(cached.data['product'], 'Premium');
    expect(cached.data['photo_id'], secondPhotoId);
    expect(cached.data.containsKey('_pending'), isFalse);
  });

  test(
    'deleting a listing with a pending update converts it to a pending delete',
    () async {
      final h = await _createHarness();
      addTearDown(h.dispose);
      h.backend.seedRow(
        _makeRow('listing-1', {
          'owner_user_id': 'farmer-1',
          'product': 'Rice',
          'photo_id': 'photo-1',
        }),
        photoBytes: Uint8List.fromList([9]),
      );
      final serverRow = (await h.repo.list()).single;

      h.backend.online = false;
      await h.repo.save(Uint8List.fromList([1, 1]), 'jpg', {
        'product': 'Jasmine',
      }, existing: serverRow);
      final pendingUpdatePhoto = h.store.readPending().single.photoId!;
      final pendingRow = (await h.repo.list()).single;
      expect(pendingRow.data['_pending'], isTrue);

      await h.repo.remove(pendingRow);

      final pending = h.store.readPending().single;
      expect(pending.kind, 'delete');
      expect(pending.id, 'listing-1');
      expect(pending.oldPhotoId, 'photo-1');
      expect(pending.photoId, isNull);
      expect(pending.extension, isNull);
      expect(pending.data, isEmpty);
      expect(await h.store.readPhoto(pendingUpdatePhoto), isNull);
      expect(h.repo.owns(pendingRow), isTrue);
      expect(await h.repo.list(), isEmpty);

      h.backend.online = true;
      expect(await h.repo.syncPending(), 1);
      expect(h.backend.deleteCalls, hasLength(1));
      expect(h.backend.deleteCalls.single.rowId, 'listing-1');
      expect(h.backend.deleteCalls.single.photoId, 'photo-1');
      expect(h.backend.rows, isEmpty);
      expect(h.store.readPending(), isEmpty);
      expect(h.store.readCache(), isEmpty);
      expect(await h.repo.syncPending(), 0);
      expect(h.backend.deleteCalls, hasLength(1));
    },
  );

  test(
    'sync treats 409 as success and keeps pending work on network errors',
    () async {
      final h = await _createHarness();
      addTearDown(h.dispose);
      h.backend.online = false;
      final bytes = Uint8List.fromList([7, 8]);
      await h.repo.save(bytes, 'jpg', {'product': 'Rice'}, existing: null);
      final op = h.store.readPending().single;

      h.backend.online = true;
      h.backend.createError = const SocketException('network down');
      await expectLater(h.repo.syncPending(), throwsA(isA<SocketException>()));
      expect(h.store.readPending(), hasLength(1));
      expect(h.store.readCache(), isEmpty);

      h.backend.createError = AppwriteException(
        'Row already exists',
        409,
        'row_already_exists',
      );
      expect(await h.repo.syncPending(), 1);
      expect(h.store.readPending(), isEmpty);
      final cached = h.store.readCache().single;
      expect(cached.$id, op.id);
      expect(cached.data['product'], 'Rice');
      expect(cached.data.containsKey('_pending'), isFalse);
      expect(await h.store.readPhoto(op.photoId!), bytes);
      expect(h.backend.createCalls, hasLength(2));
    },
  );

  test('offline pagination includes pending creates and resumes from pending cursors', () async {
    final h = await _createHarness();
    addTearDown(h.dispose);
    await h.store.writeCache([
      _makeRow('r1', {'product': 'Rice'}),
      _makeRow('r2', {'product': 'Maize'}),
      _makeRow('r3', {'product': 'Bean'}),
    ]);
    await h.store.upsertPending(
      _pendingCreate('p1', '2026-12-24T12:00:00.000Z', product: 'Sesame'),
    );
    await h.store.upsertPending(
      _pendingCreate('p2', '2026-12-24T13:00:00.000Z', product: 'Peanut'),
    );
    h.backend.online = false;

    final first = await h.repo.listPage(limit: 2);
    expect(first.rows.map((row) => row.$id), ['p2', 'p1']);
    expect(first.rows.every((row) => row.data['_pending'] == true), isTrue);
    expect(first.hasMore, isTrue);
    expect(first.nextCursor, 'p1');
    expect(h.backend.pageCalls, isEmpty);

    final second = await h.repo.listPage(cursor: first.nextCursor, limit: 2);
    expect(second.rows.map((row) => row.$id), ['r1', 'r2']);
    expect(second.hasMore, isTrue);
    expect(second.nextCursor, 'r2');

    final third = await h.repo.listPage(cursor: second.nextCursor, limit: 2);
    expect(third.rows.map((row) => row.$id), ['r3']);
    expect(third.hasMore, isFalse);
    expect(third.nextCursor, isNull);
  });

  test('online pagination translates pending cursors to first page and caches photos', () async {
    final h = await _createHarness();
    addTearDown(h.dispose);
    h.backend.seedRow(_makeRow('r1', {'product': 'Rice'}));
    h.backend.seedRow(_makeRow('r2', {'product': 'Maize'}));
    h.backend.seedRow(_makeRow('r3', {'product': 'Bean'}));
    await h.store.upsertPending(
      _pendingCreate('p1', '2026-12-24T12:00:00.000Z', product: 'Sesame'),
    );
    await h.store.writeCache([
      _makeRow('r1', {'product': 'Rice'}),
      _makeRow('r2', {'product': 'Maize'}),
      _makeRow('r3', {'product': 'Bean'}),
    ]);

    // Offline pagination can hand back a pending row id as the cursor.
    h.backend.online = false;
    final offline = await h.repo.listPage(cursor: null, limit: 1);
    expect(offline.rows.map((row) => row.$id), ['p1']);
    expect(offline.nextCursor, 'p1');

    // Coming back online must not send the pending id to Appwrite.
    h.backend.online = true;
    final online = await h.repo.listPage(cursor: 'p1', limit: 2);
    expect(h.backend.pageCalls, hasLength(1));
    expect(h.backend.pageCalls.single.cursor, isNull);
    expect(h.backend.pageCalls.single.limit, 2);
    expect(online.rows.first.$id, 'p1');
    expect(online.nextCursor, 'r2');

    final photoBytes = Uint8List.fromList([5, 6, 7]);
    h.backend.photos['remote-photo'] = photoBytes;
    expect(await h.repo.photo('remote-photo'), photoBytes);
    expect(h.backend.photoCalls, 1);
    expect(await h.store.readPhoto('remote-photo'), photoBytes);

    h.backend.online = false;
    expect(await h.repo.photo('remote-photo'), photoBytes);
    expect(h.backend.photoCalls, 1);
  });

  test(
    'offline list falls back to cache merged with pending and hides deletes',
    () async {
      final h = await _createHarness();
      addTearDown(h.dispose);
      await h.store.writeCache([
        _makeRow('r1', {'product': 'Rice', 'owner_user_id': 'farmer-1'}),
        _makeRow('r2', {'product': 'Maize', 'owner_user_id': 'farmer-1'}),
      ]);
      await h.store.upsertPending(
        const MarketPendingOp(
          kind: 'delete',
          id: 'r1',
          owner: 'farmer-1',
          data: {},
          createdAt: '2026-12-24T12:00:00.000Z',
          updatedAt: '2026-12-24T12:00:00.000Z',
        ),
      );
      h.backend.online = false;

      final rows = await h.repo.list();
      expect(rows.map((row) => row.$id), ['r2']);
    },
  );

  test(
    'local listing rate guard blocks publishing before the backend',
    () async {
      var now = DateTime.utc(2026, 12, 27, 10);
      final h = await _createHarness(clock: () => now, maxPerMinute: 2);
      addTearDown(h.dispose);
      final bytes = Uint8List.fromList([1, 2, 3]);
      final data = {
        'product': 'Rice',
        'condition': 'dry',
        'price_unit': 'viss',
        'price_mmk': 1000,
        'quantity_viss': 10,
      };

      await h.repo.save(bytes, 'jpg', data);
      await h.repo.save(bytes, 'jpg', data);
      expect(h.backend.createCalls, hasLength(2));

      await expectLater(
        h.repo.save(bytes, 'jpg', data),
        throwsA(
          isA<MarketListingException>().having(
            (e) => e.code,
            'code',
            'rate_limited',
          ),
        ),
      );
      expect(h.backend.createCalls, hasLength(2));
      expect(h.store.readPending(), isEmpty);

      now = now.add(const Duration(minutes: 1, seconds: 1));
      await h.repo.save(bytes, 'jpg', data);
      expect(h.backend.createCalls, hasLength(3));
    },
  );

  test('offline listing queue rejects new changes when full', () async {
    final h = await _createHarness(maxQueuedListings: 1);
    addTearDown(h.dispose);
    h.backend.online = false;
    final bytes = Uint8List.fromList([1, 2, 3]);
    final data = {
      'product': 'Rice',
      'condition': 'dry',
      'price_unit': 'viss',
      'price_mmk': 1000,
      'quantity_viss': 10,
    };

    await h.repo.save(bytes, 'jpg', data);
    expect(h.store.readPending(), hasLength(1));

    await expectLater(
      h.repo.save(bytes, 'jpg', {...data, 'product': 'Maize'}),
      throwsA(
        isA<MarketListingException>().having(
          (e) => e.code,
          'code',
          'queue_full',
        ),
      ),
    );
    expect(h.store.readPending(), hasLength(1));
  });

  test('server 429 surfaces as rate_limited instead of queueing', () async {
    final h = await _createHarness();
    addTearDown(h.dispose);
    h.backend.createError = AppwriteException(
      'Too many requests',
      429,
      'general_rate_limit_exceeded',
    );
    final bytes = Uint8List.fromList([1, 2, 3]);
    final data = {
      'product': 'Rice',
      'condition': 'dry',
      'price_unit': 'viss',
      'price_mmk': 1000,
      'quantity_viss': 10,
    };

    await expectLater(
      h.repo.save(bytes, 'jpg', data),
      throwsA(
        isA<MarketListingException>().having(
          (e) => e.code,
          'code',
          'rate_limited',
        ),
      ),
    );
    expect(h.store.readPending(), isEmpty);
    expect(h.syncRequests, isEmpty);
  });
}

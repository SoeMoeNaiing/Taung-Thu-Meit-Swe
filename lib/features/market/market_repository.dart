import 'dart:typed_data';

import 'package:appwrite/appwrite.dart';
import 'package:appwrite/models.dart' as models;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/config/appwrite_config.dart';
import '../../core/i18n/shared_preferences_provider.dart';
import '../../core/services/auth/session_provider.dart';
import '../../core/services/sync/offline_sync_status.dart';
import '../../core/services/sync/sync_hooks.dart';
import 'market_backend.dart';
import 'market_listing_rate_guard.dart';
import 'market_local_store.dart';

export 'market_backend.dart' show MarketPage, PhotoCleanupFailed;
export 'market_listing_rate_guard.dart'
    show MarketListingException, MarketListingRateGuard;

String digits(String input) => input.trim().replaceAllMapped(
  RegExp('[၀-၉]'),
  (m) => (m[0]!.codeUnitAt(0) - 0x1040).toString(),
);

enum Unit {
  viss,
  tin;

  int get weight => this == tin ? 15 : 1;
  String get label => this == tin ? 'တင်း' : 'ပိဿာ';
}

double? stock(String input, Unit unit) {
  final value = digits(input);
  if (!RegExp(r'^\d{1,8}(\.\d{1,3})?$').hasMatch(value)) return null;
  final weight = double.parse(value) * unit.weight;
  return weight > 0 && weight <= 15000000
      ? double.parse(weight.toStringAsFixed(3))
      : null;
}

int? price(String input) {
  final value = digits(input);
  if (!RegExp(r'^\d{1,10}$').hasMatch(value)) return null;
  final amount = int.parse(value);
  return amount > 0 && amount <= 1000000000 ? amount : null;
}

String number(num n) =>
    n.toStringAsFixed(4).replaceFirst(RegExp(r'\.?0+$'), '');
String weights(num viss) =>
    '${number(viss)} ပိဿာ  ≈  ${number(viss / 15)} တင်း';

final marketProvider = Provider((ref) {
  final prefs = ref.watch(sharedPreferencesProvider);
  final store = MarketLocalStore(prefs: prefs);
  return MarketRepository(
    currentUserId: ref.watch(currentUserIdProvider),
    localStore: store,
    onLocalChange: () {
      try {
        ref.read(syncRevisionProvider.notifier).bump();
      } catch (_) {}
    },
    onSyncRequested: () => requestSync(ref, const SyncRequest(market: true)),
  );
});
final listingsProvider = FutureProvider.autoDispose(
  (ref) => ref.watch(marketProvider).list(),
);

String listingPhoto(models.Row row) =>
    row.data['photo_id'] as String? ?? row.$id;

/// Ownership rule for produce listings:
/// - New rows carry `owner_user_id`; it wins when both the row and current
///   farmer identity are present.
/// - Legacy rows (no owner field) fall back to the Appwrite anonymous-session
///   row permission.
bool isListingOwnedBy(
  models.Row row, {
  String? currentUserId,
  String? sessionUserId,
}) {
  final owner = (row.data['owner_user_id'] as String?)?.trim();
  final userId = currentUserId?.trim();
  final hasFarmerIdentity =
      userId != null && userId.isNotEmpty && userId != kFallbackGuestUserId;
  if (owner != null && owner.isNotEmpty && hasFarmerIdentity) {
    return owner == userId;
  }
  final session = sessionUserId?.trim();
  return session != null &&
      session.isNotEmpty &&
      row.$permissions.contains(Permission.delete(Role.user(session)));
}

class MarketRepository {
  factory MarketRepository({
    String? currentUserId,
    MarketLocalStore? localStore,
    MarketBackend? backend,
    MarketListingRateGuard? rateGuard,
    void Function()? onLocalChange,
    void Function()? onSyncRequested,
  }) => MarketRepository._(
    currentUserId,
    localStore,
    backend ?? AppwriteMarketBackend(),
    rateGuard ??
        (localStore == null
            ? null
            : MarketListingRateGuard(prefs: localStore.prefs)),
    onLocalChange,
    onSyncRequested,
  );

  MarketRepository._(
    this.currentUserId,
    this._localStore,
    this._backend,
    this._rateGuard,
    this._onLocalChange,
    this._onSyncRequested,
  );

  final String? currentUserId;
  final MarketBackend _backend;
  final MarketLocalStore? _localStore;
  final MarketListingRateGuard? _rateGuard;
  final void Function()? _onLocalChange;
  final void Function()? _onSyncRequested;

  String? get _farmerUserId {
    final id = currentUserId?.trim();
    if (id == null || id.isEmpty || id == kFallbackGuestUserId) return null;
    return id;
  }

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

  String get _rateKey {
    final farmer = _farmerUserId;
    if (farmer != null) return farmer;
    final id = currentUserId?.trim();
    return id == null || id.isEmpty ? 'guest' : id;
  }

  Future<void> _reserveListingQuota() async {
    final guard = _rateGuard;
    if (guard == null) return;
    final decision = await guard.reserve(_rateKey);
    if (!decision.allowed) {
      throw MarketListingException(
        'rate_limited',
        decision.scope == 'hour'
            ? 'You have reached the hourly listing limit. Please try again later.'
            : 'Too many listing changes in a short time. Please wait a moment and try again.',
      );
    }
  }

  void _ensureQueueCapacity(MarketLocalStore store) {
    final maxQueued =
        _rateGuard?.maxQueuedListings ??
        MarketListingRateGuard.defaultMaxQueuedListings;
    if (store.readPending().length >= maxQueued) {
      throw const MarketListingException(
        'queue_full',
        'Too many changes are waiting to sync. Connect to the internet and try again.',
      );
    }
  }

  MarketListingException _serverRateLimited() => const MarketListingException(
    'rate_limited',
    'The market service is receiving too many changes right now. Please wait a moment and try again.',
  );

  bool owns(models.Row row) {
    if (_localStore?.pendingFor(row.$id) != null) return true;
    return isListingOwnedBy(
      row,
      currentUserId: currentUserId,
      sessionUserId: _backend.sessionUserId,
    );
  }

  Future<List<models.Row>> list() async {
    final store = _localStore;
    try {
      final rows = await _backend.list();
      if (store != null) {
        await store.writeCache(rows);
        return _merge(rows, store.readPending());
      }
      return rows;
    } catch (error) {
      if (store != null && isOfflineNetworkError(error)) {
        return _merge(store.readCache(), store.readPending());
      }
      rethrow;
    }
  }

  /// Cursor-paginated feed ordered newest first. Fetches one extra row to
  /// report whether another page exists without an extra request.
  Future<MarketPage> listPage({String? cursor, int limit = 12}) async {
    if (limit < 1 || limit > 100) {
      throw ArgumentError.value(limit, 'limit', 'Must be 1..100');
    }
    final store = _localStore;
    final localCursor =
        cursor != null &&
        cursor.isNotEmpty &&
        store?.pendingFor(cursor) != null;
    final firstPage = cursor == null || cursor.isEmpty || localCursor;
    try {
      final page = await _backend.listPage(
        cursor: localCursor ? null : cursor,
        limit: limit,
      );
      if (store == null) return page;
      await _cachePage(store, page.rows, firstPage: firstPage);
      final merged = _merge(
        page.rows,
        store.readPending(),
        includeCreates: firstPage,
        includeOrphanUpdates: false,
      );
      // Keep pagination anchored to server row ids so a pending local row can
      // never be sent back to Appwrite as a cursor.
      return MarketPage(
        rows: merged,
        hasMore: page.hasMore,
        nextCursor: page.rows.isEmpty ? null : page.rows.last.$id,
      );
    } catch (error) {
      if (store != null && isOfflineNetworkError(error)) {
        return _offlinePage(store, cursor: cursor, limit: limit);
      }
      rethrow;
    }
  }

  Future<void> _cachePage(
    MarketLocalStore store,
    List<models.Row> rows, {
    required bool firstPage,
  }) async {
    try {
      final existing = store.readCache();
      final pageById = {for (final row in rows) row.$id: row};
      final result = <models.Row>[];
      if (firstPage) {
        result.addAll(rows);
        final seen = {for (final row in rows) row.$id};
        for (final row in existing) {
          if (seen.add(row.$id)) result.add(row);
        }
      } else {
        final seen = <String>{};
        for (final row in existing) {
          final replacement = pageById[row.$id];
          if (replacement != null) {
            result.add(replacement);
            seen.add(row.$id);
          } else {
            result.add(row);
          }
        }
        for (final row in rows) {
          if (seen.add(row.$id)) result.add(row);
        }
      }
      await store.writeCache(result);
    } catch (_) {
      // Cache updates are best effort.
    }
  }

  MarketPage _offlinePage(
    MarketLocalStore store, {
    String? cursor,
    required int limit,
  }) {
    final cached = store.readCache();
    final merged = _merge(cached, store.readPending());
    final serverIds = {for (final row in cached) row.$id};
    var start = 0;
    if (cursor != null && cursor.isNotEmpty) {
      final index = merged.indexWhere((row) => row.$id == cursor);
      if (index < 0) {
        return const MarketPage(rows: [], hasMore: false, nextCursor: null);
      }
      start = index + 1;
    }
    if (start >= merged.length) {
      return const MarketPage(rows: [], hasMore: false, nextCursor: null);
    }
    final end = (start + limit).clamp(0, merged.length);
    final rows = merged.sublist(start, end);
    final hasMore = end < merged.length;
    String? nextCursor;
    if (hasMore) {
      for (final row in rows.reversed) {
        if (serverIds.contains(row.$id)) {
          nextCursor = row.$id;
          break;
        }
      }
      nextCursor ??= rows.isEmpty ? null : rows.last.$id;
    }
    return MarketPage(rows: rows, hasMore: hasMore, nextCursor: nextCursor);
  }

  Future<Uint8List> photo(String id) async {
    final store = _localStore;
    if (store != null) {
      final local = await store.readPhoto(id);
      if (local != null) return local;
    }
    final bytes = await _backend.photo(id);
    if (store != null) {
      await _safeWritePhoto(store, id, bytes);
    }
    return bytes;
  }

  Future<void> save(
    Uint8List? bytes,
    String extension,
    Map<String, dynamic> data, {
    models.Row? existing,
  }) async {
    final store = _localStore;
    final farmer = _farmerUserId;
    if (existing == null && bytes == null) {
      throw ArgumentError('Missing listing photo');
    }
    if (existing != null) {
      await _ensureCanModify(
        existing,
        'Only the seller can edit this listing.',
      );
      final pending = store?.pendingFor(existing.$id);
      if (pending != null) {
        await _reserveListingQuota();
        await _collapsePendingEdit(
          store!,
          pending,
          bytes: bytes,
          extension: extension,
          data: data,
          fallbackRow: existing,
          farmer: farmer,
        );
        return;
      }
    }
    await _reserveListingQuota();

    final payload = <String, dynamic>{...data, 'owner_user_id': ?farmer};
    final now = DateTime.now().toUtc().toIso8601String();
    if (existing == null) {
      final photoBytes = bytes;
      if (photoBytes == null) {
        throw ArgumentError('Missing listing photo');
      }
      final id = ID.unique();
      final photoId = id;
      try {
        final row = await _backend.createListing(
          rowId: id,
          photoId: photoId,
          data: payload,
          bytes: photoBytes,
          extension: extension,
          ownerUserId: farmer,
        );
        if (store != null) {
          await store.upsertCache(_stripPendingMarker(row));
          await _safeWritePhoto(store, photoId, photoBytes);
        }
        _notifyLocalChange();
        return;
      } catch (error) {
        if (error is AppwriteException && error.code == 429) {
          throw _serverRateLimited();
        }
        if (store != null && isOfflineNetworkError(error)) {
          _ensureQueueCapacity(store);
          await _safeWritePhoto(store, photoId, photoBytes);
          await store.upsertPending(
            MarketPendingOp(
              kind: 'create',
              id: id,
              owner: farmer ?? '',
              data: payload,
              photoId: photoId,
              extension: extension,
              createdAt: now,
              updatedAt: now,
            ),
          );
          _notifyLocalChange();
          _requestSync();
          return;
        }
        rethrow;
      }
    }

    final newPhotoId = bytes == null ? null : ID.unique();
    final oldPhotoId = bytes == null ? null : listingPhoto(existing);
    final pendingData = <String, dynamic>{...payload, 'photo_id': ?newPhotoId};
    try {
      final row = await _backend.updateListing(
        rowId: existing.$id,
        data: payload,
        bytes: bytes,
        extension: extension,
        newPhotoId: newPhotoId,
        oldPhotoId: oldPhotoId,
        ownerUserId: farmer,
      );
      if (store != null) {
        await store.upsertCache(_stripPendingMarker(row));
        if (newPhotoId != null && bytes != null) {
          await _safeWritePhoto(store, newPhotoId, bytes);
          if (oldPhotoId != null && oldPhotoId != newPhotoId) {
            await _safeDeletePhoto(store, oldPhotoId);
          }
        }
      }
      _notifyLocalChange();
      return;
    } catch (error) {
      if (error is AppwriteException && error.code == 429) {
        throw _serverRateLimited();
      }
      if (store != null && isOfflineNetworkError(error)) {
        _ensureQueueCapacity(store);
        if (newPhotoId != null && bytes != null) {
          await _safeWritePhoto(store, newPhotoId, bytes);
        }
        await store.upsertPending(
          MarketPendingOp(
            kind: 'update',
            id: existing.$id,
            owner: farmer ?? '',
            data: pendingData,
            photoId: newPhotoId,
            extension: bytes == null ? null : extension,
            oldPhotoId: oldPhotoId,
            createdAt: now,
            updatedAt: now,
          ),
        );
        _notifyLocalChange();
        _requestSync();
        return;
      }
      rethrow;
    }
  }

  Future<void> _collapsePendingEdit(
    MarketLocalStore store,
    MarketPendingOp pending, {
    required Uint8List? bytes,
    required String extension,
    required Map<String, dynamic> data,
    required models.Row fallbackRow,
    required String? farmer,
  }) async {
    if (pending.isDelete) {
      throw StateError('Only the seller can edit this listing.');
    }
    final now = DateTime.now().toUtc().toIso8601String();
    final payload = <String, dynamic>{...data, 'owner_user_id': ?farmer};
    if (pending.isCreate) {
      var photoId = pending.photoId ?? pending.id;
      var nextExtension = pending.extension;
      if (bytes != null) {
        final previousPhoto = photoId;
        photoId = ID.unique();
        nextExtension = extension;
        await _safeWritePhoto(store, photoId, bytes);
        if (previousPhoto != photoId) {
          await _safeDeletePhoto(store, previousPhoto);
        }
        payload['photo_id'] = photoId;
      } else if (pending.data['photo_id'] is String) {
        payload['photo_id'] = pending.data['photo_id'];
      }
      await store.upsertPending(
        pending.copyWith(
          kind: 'create',
          owner: pending.owner.isEmpty ? (farmer ?? '') : pending.owner,
          data: payload,
          photoId: photoId,
          extension: nextExtension,
          clearOldPhotoId: true,
          updatedAt: now,
        ),
      );
      _notifyLocalChange();
      _requestSync();
      return;
    }

    // Pending update: keep one collapsed update operation.
    var photoId = pending.photoId;
    var extensionValue = pending.extension;
    var oldPhotoId = pending.oldPhotoId;
    if (bytes != null) {
      final previousPhoto = photoId;
      photoId = ID.unique();
      extensionValue = extension;
      oldPhotoId ??= _originalServerPhotoId(pending.id, fallbackRow);
      await _safeWritePhoto(store, photoId, bytes);
      if (previousPhoto != null && previousPhoto != photoId) {
        await _safeDeletePhoto(store, previousPhoto);
      }
    }
    if (photoId != null && photoId.isNotEmpty) {
      payload['photo_id'] = photoId;
    } else {
      payload.remove('photo_id');
    }
    await store.upsertPending(
      pending.copyWith(
        kind: 'update',
        owner: pending.owner.isEmpty ? (farmer ?? '') : pending.owner,
        data: payload,
        photoId: photoId,
        clearPhotoId: photoId == null || photoId.isEmpty,
        extension: extensionValue,
        clearExtension: extensionValue == null || extensionValue.isEmpty,
        oldPhotoId: oldPhotoId,
        clearOldPhotoId: oldPhotoId == null || oldPhotoId.isEmpty,
        updatedAt: now,
      ),
    );
    _notifyLocalChange();
    _requestSync();
  }

  Future<void> remove(models.Row row) async {
    final store = _localStore;
    final farmer = _farmerUserId;
    final pending = store?.pendingFor(row.$id);
    if (pending != null) {
      if (pending.isDelete) return;
      if (pending.isCreate) {
        await store!.removePending(row.$id);
        await _safeDeletePhoto(store, pending.photoId ?? pending.id);
        await _safeDeletePhoto(store, pending.id);
        _notifyLocalChange();
        return;
      }
      // Pending update becomes a pending delete.
      final serverPhoto =
          pending.oldPhotoId ??
          _originalServerPhotoId(row.$id, row) ??
          listingPhoto(row);
      await store!.upsertPending(
        pending.copyWith(
          kind: 'delete',
          data: const <String, dynamic>{},
          clearPhotoId: true,
          clearExtension: true,
          oldPhotoId: serverPhoto,
          clearOldPhotoId: serverPhoto.isEmpty,
          updatedAt: DateTime.now().toUtc().toIso8601String(),
        ),
      );
      if (pending.photoId != null && pending.photoId != serverPhoto) {
        await _safeDeletePhoto(store, pending.photoId!);
      }
      _notifyLocalChange();
      _requestSync();
      return;
    }

    await _ensureCanModify(row, 'Only the seller can delete this listing.');
    final photoId = listingPhoto(row);
    try {
      await _backend.deleteListing(rowId: row.$id, photoId: photoId);
      if (store != null) {
        await store.removeFromCache(row.$id);
        await _safeDeletePhoto(store, photoId);
      }
      _notifyLocalChange();
      return;
    } catch (error) {
      if (error is AppwriteException && error.code == 429) {
        throw _serverRateLimited();
      }
      if (store != null && isOfflineNetworkError(error)) {
        _ensureQueueCapacity(store);
        final now = DateTime.now().toUtc().toIso8601String();
        await store.upsertPending(
          MarketPendingOp(
            kind: 'delete',
            id: row.$id,
            owner: farmer ?? '',
            data: const <String, dynamic>{},
            oldPhotoId: photoId,
            createdAt: now,
            updatedAt: now,
          ),
        );
        _notifyLocalChange();
        _requestSync();
        return;
      }
      rethrow;
    }
  }

  /// Pushes all queued local market changes to Appwrite. Safe to call
  /// repeatedly; deterministic ids and 409 handling make retries idempotent.
  Future<int> syncPending() async {
    final store = _localStore;
    if (store == null) return 0;
    final ops = List<MarketPendingOp>.of(store.readPending());
    var synced = 0;
    Object? firstError;
    StackTrace? firstStack;
    for (final snapshot in ops) {
      final op = store.pendingFor(snapshot.id);
      if (op == null) continue;
      try {
        final row = await _pushOp(op, store);
        await _applySyncedOp(store, op, returnedRow: row);
        synced++;
        _notifyLocalChange();
      } on AppwriteException catch (error) {
        if (error.code == 409) {
          await _applySyncedOp(store, op);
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

  Future<models.Row?> _pushOp(
    MarketPendingOp op,
    MarketLocalStore store,
  ) async {
    final farmer = _farmerUserId;
    final owner = op.owner.trim().isEmpty ? farmer : op.owner.trim();
    if (op.isCreate) {
      final photoId = op.photoId ?? op.id;
      final bytes = await store.readPhoto(photoId);
      if (bytes == null) {
        throw StateError('Missing local listing photo');
      }
      final data = <String, dynamic>{...op.data};
      if (photoId != op.id) data['photo_id'] = photoId;
      return _backend.createListing(
        rowId: op.id,
        photoId: photoId,
        data: data,
        bytes: bytes,
        extension: op.extension ?? 'jpg',
        ownerUserId: owner,
      );
    }
    if (op.isUpdate) {
      final photoId = op.photoId;
      Uint8List? bytes;
      if (photoId != null && photoId.isNotEmpty) {
        bytes = await store.readPhoto(photoId);
        if (bytes == null) {
          throw StateError('Missing local listing photo');
        }
      }
      final data = <String, dynamic>{...op.data};
      if (photoId != null && photoId.isNotEmpty) {
        data['photo_id'] = photoId;
      }
      return _backend.updateListing(
        rowId: op.id,
        data: data,
        bytes: bytes,
        extension: op.extension,
        newPhotoId: photoId,
        oldPhotoId: op.oldPhotoId,
        ownerUserId: owner,
      );
    }
    await _backend.deleteListing(rowId: op.id, photoId: op.oldPhotoId);
    return null;
  }

  Future<void> _applySyncedOp(
    MarketLocalStore store,
    MarketPendingOp op, {
    models.Row? returnedRow,
  }) async {
    if (op.isDelete) {
      final cached = _cacheRow(store, op.id);
      if (cached != null) {
        await _safeDeletePhoto(store, listingPhoto(cached));
      }
      if (op.oldPhotoId != null) {
        await _safeDeletePhoto(store, op.oldPhotoId!);
      }
      if (op.photoId != null) {
        await _safeDeletePhoto(store, op.photoId!);
      }
      await store.removeFromCache(op.id);
      await store.removePending(op.id);
      return;
    }
    final row =
        returnedRow ??
        _rowFromOp(op, existing: _cacheRow(store, op.id), markPending: false);
    await store.upsertCache(_stripPendingMarker(row));
    await store.removePending(op.id);
    if (op.isUpdate &&
        op.photoId != null &&
        op.oldPhotoId != null &&
        op.photoId != op.oldPhotoId) {
      await _safeDeletePhoto(store, op.oldPhotoId!);
    }
  }

  Future<void> _ensureCanModify(models.Row row, String message) async {
    if (owns(row)) return;
    final owner = (row.data['owner_user_id'] as String?)?.trim();
    final farmer = _farmerUserId;
    if (owner != null &&
        owner.isNotEmpty &&
        farmer != null &&
        owner != farmer) {
      throw StateError(message);
    }
    try {
      await _backend.ensureSession();
    } catch (error) {
      if (!isOfflineNetworkError(error)) rethrow;
    }
    if (!owns(row)) throw StateError(message);
  }

  String? _originalServerPhotoId(String id, models.Row fallbackRow) {
    final cached = _cacheRow(_localStore, id);
    if (cached != null) return listingPhoto(cached);
    return listingPhoto(fallbackRow);
  }

  models.Row? _cacheRow(MarketLocalStore? store, String id) {
    if (store == null) return null;
    for (final row in store.readCache()) {
      if (row.$id == id) return row;
    }
    return null;
  }

  List<models.Row> _merge(
    List<models.Row> baseRows,
    List<MarketPendingOp> ops, {
    bool includeCreates = true,
    bool includeOrphanUpdates = true,
  }) {
    if (ops.isEmpty) return baseRows;
    final byId = {for (final op in ops) op.id: op};
    final result = <models.Row>[];
    final seen = <String>{};
    for (final row in baseRows) {
      final op = byId[row.$id];
      if (op == null) {
        result.add(row);
        seen.add(row.$id);
        continue;
      }
      seen.add(row.$id);
      if (op.isDelete) continue;
      result.add(_rowFromOp(op, existing: row));
    }
    final creates = <MarketPendingOp>[];
    for (final op in ops) {
      if (seen.contains(op.id)) continue;
      if (op.isCreate) {
        if (includeCreates) creates.add(op);
      } else if (op.isUpdate && includeOrphanUpdates) {
        result.add(_rowFromOp(op));
      }
    }
    if (creates.isNotEmpty) {
      creates.sort((a, b) => b.createdAt.compareTo(a.createdAt));
      return [for (final op in creates) _rowFromOp(op), ...result];
    }
    return result;
  }

  models.Row _rowFromOp(
    MarketPendingOp op, {
    models.Row? existing,
    bool markPending = true,
  }) {
    final data = <String, dynamic>{
      if (existing != null) ...existing.data,
      ...op.data,
    };
    data.remove('_pending');
    if (markPending) data['_pending'] = true;
    final photoId = op.photoId;
    if (photoId != null && photoId.isNotEmpty) {
      if (op.isUpdate || op.isCreate) data['photo_id'] = photoId;
    } else if (op.isCreate && data['photo_id'] is! String) {
      // listingPhoto falls back to row id when photo_id is absent.
    }
    final now = DateTime.now().toUtc().toIso8601String();
    final createdAt =
        existing?.$createdAt ?? (op.createdAt.isNotEmpty ? op.createdAt : now);
    final updatedAt = op.updatedAt.isNotEmpty
        ? op.updatedAt
        : (existing?.$updatedAt ?? createdAt);
    return models.Row.fromMap({
      r'$id': op.id,
      r'$sequence': existing?.$sequence ?? op.id,
      r'$tableId': existing?.$tableId ?? 'produce_listings',
      r'$databaseId': existing?.$databaseId ?? AppwriteConfig.databaseId,
      r'$createdAt': createdAt,
      r'$updatedAt': updatedAt,
      r'$permissions': existing?.$permissions ?? const <String>[],
      'data': data,
    });
  }

  models.Row _stripPendingMarker(models.Row row) {
    if (!row.data.containsKey('_pending')) return row;
    final data = Map<String, dynamic>.from(row.data)..remove('_pending');
    return models.Row.fromMap({
      r'$id': row.$id,
      r'$sequence': row.$sequence,
      r'$tableId': row.$tableId,
      r'$databaseId': row.$databaseId,
      r'$createdAt': row.$createdAt,
      r'$updatedAt': row.$updatedAt,
      r'$permissions': row.$permissions,
      'data': data,
    });
  }

  Future<void> _safeWritePhoto(
    MarketLocalStore store,
    String id,
    Uint8List bytes,
  ) async {
    try {
      await store.writePhoto(id, bytes);
    } catch (_) {
      // Local photo caching is best effort.
    }
  }

  Future<void> _safeDeletePhoto(MarketLocalStore store, String id) async {
    try {
      await store.deletePhoto(id);
    } catch (_) {}
  }
}

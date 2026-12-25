import 'dart:typed_data';

import 'package:appwrite/appwrite.dart';
import 'package:appwrite/models.dart' as models;

import '../../core/config/appwrite_config.dart';

/// One cursor page of the public produce market.
class MarketPage {
  const MarketPage({
    required this.rows,
    required this.hasMore,
    required this.nextCursor,
  });

  final List<models.Row> rows;
  final bool hasMore;
  final String? nextCursor;
}

class PhotoCleanupFailed implements Exception {
  const PhotoCleanupFailed();
}

/// Network/storage boundary for produce listings. Keeping this interface small
/// makes offline-first repository logic testable without a live Appwrite.
abstract class MarketBackend {
  Future<String> ensureSession();
  String? get sessionUserId;
  Future<List<models.Row>> list();
  Future<MarketPage> listPage({String? cursor, int limit = 12});
  Future<Uint8List> photo(String id);

  Future<models.Row> createListing({
    required String rowId,
    required String photoId,
    required Map<String, dynamic> data,
    required Uint8List bytes,
    required String extension,
    String? ownerUserId,
  });

  Future<models.Row> updateListing({
    required String rowId,
    required Map<String, dynamic> data,
    Uint8List? bytes,
    String? extension,
    String? newPhotoId,
    String? oldPhotoId,
    String? ownerUserId,
  });

  Future<void> deleteListing({required String rowId, String? photoId});
}

class AppwriteMarketBackend implements MarketBackend {
  AppwriteMarketBackend({Client? client})
    : _client =
          client ??
          (Client()
            ..setEndpoint(AppwriteConfig.endpoint)
            ..setProject(AppwriteConfig.projectId)) {
    _tables = TablesDB(_client);
    _storage = Storage(_client);
  }

  // Use only the farmer's session, independent of any legacy API key.
  final Client _client;
  late final TablesDB _tables;
  late final Storage _storage;
  static const _db = AppwriteConfig.databaseId,
      _table = 'produce_listings',
      _bucket = AppwriteConfig.shopsBucketId;
  String? _uid;

  @override
  String? get sessionUserId => _uid;

  @override
  Future<String> ensureSession() async {
    final account = Account(_client);
    try {
      return _uid = (await account.get()).$id;
    } on AppwriteException catch (e) {
      if (e.code != 401) rethrow;
      return _uid = (await account.createAnonymousSession()).userId;
    }
  }

  @override
  Future<List<models.Row>> list() async {
    await ensureSession();
    final result = <models.Row>[];
    while (true) {
      final page = await _tables.listRows(
        databaseId: _db,
        tableId: _table,
        queries: [
          Query.orderDesc(r'$createdAt'),
          Query.limit(100),
          if (result.isNotEmpty) Query.cursorAfter(result.last.$id),
        ],
      );
      result.addAll(page.rows);
      if (page.rows.length < 100) return result;
    }
  }

  /// Cursor-paginated feed ordered newest first. Fetches one extra row to
  /// report whether another page exists without an extra request.
  @override
  Future<MarketPage> listPage({String? cursor, int limit = 12}) async {
    if (limit < 1 || limit > 100) {
      throw ArgumentError.value(limit, 'limit', 'Must be 1..100');
    }
    await ensureSession();
    final page = await _tables.listRows(
      databaseId: _db,
      tableId: _table,
      queries: [
        Query.orderDesc(r'$createdAt'),
        if (cursor != null && cursor.isNotEmpty) Query.cursorAfter(cursor),
        Query.limit(limit + 1),
      ],
    );
    final hasMore = page.rows.length > limit;
    final rows = hasMore
        ? page.rows.take(limit).toList(growable: false)
        : page.rows;
    return MarketPage(
      rows: rows,
      hasMore: hasMore,
      nextCursor: rows.isEmpty ? null : rows.last.$id,
    );
  }

  @override
  Future<Uint8List> photo(String id) async {
    await ensureSession();
    return _storage.getFileView(bucketId: _bucket, fileId: id);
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
    final session = await ensureSession();
    final payload = <String, dynamic>{
      ...data,
      if (ownerUserId != null && ownerUserId.trim().isNotEmpty)
        'owner_user_id': ownerUserId.trim(),
    };
    await _uploadPhoto(
      fileId: photoId,
      bytes: bytes,
      extension: extension,
      sessionUserId: session,
    );
    try {
      return await _tables.createRow(
        databaseId: _db,
        tableId: _table,
        rowId: rowId,
        data: payload,
      );
    } on AppwriteException catch (e) {
      if (e.code == 409) {
        try {
          return await _tables.getRow(
            databaseId: _db,
            tableId: _table,
            rowId: rowId,
          );
        } catch (_) {
          return _syntheticRow(rowId, payload);
        }
      }
      if ((e.code ?? 0) >= 400 && (e.code ?? 0) < 500) {
        await _cleanupNewPhoto(photoId);
      }
      rethrow;
    }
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
    final session = await ensureSession();
    final payload = <String, dynamic>{
      ...data,
      if (ownerUserId != null && ownerUserId.trim().isNotEmpty)
        'owner_user_id': ownerUserId.trim(),
    };
    final hasNewPhoto =
        bytes != null && newPhotoId != null && newPhotoId.isNotEmpty;
    if (hasNewPhoto) {
      await _uploadPhoto(
        fileId: newPhotoId,
        bytes: bytes,
        extension: extension ?? 'jpg',
        sessionUserId: session,
      );
    }
    models.Row updated;
    try {
      updated = await _tables.updateRow(
        databaseId: _db,
        tableId: _table,
        rowId: rowId,
        data: {...payload, if (hasNewPhoto) 'photo_id': newPhotoId},
      );
    } on AppwriteException catch (e) {
      if (hasNewPhoto && (e.code ?? 0) >= 400 && (e.code ?? 0) < 500) {
        await _cleanupNewPhoto(newPhotoId);
      }
      rethrow;
    }
    if (hasNewPhoto &&
        oldPhotoId != null &&
        oldPhotoId.isNotEmpty &&
        oldPhotoId != newPhotoId) {
      await _deleteOldPhoto(oldPhotoId);
    }
    return updated;
  }

  @override
  Future<void> deleteListing({
    required String rowId,
    String? photoId,
  }) async {
    await ensureSession();
    try {
      await _tables.deleteRow(databaseId: _db, tableId: _table, rowId: rowId);
    } on AppwriteException catch (e) {
      if (e.code != 404) rethrow;
    }
    if (photoId != null && photoId.isNotEmpty) {
      await _deleteOldPhoto(photoId);
    }
  }

  Future<void> _uploadPhoto({
    required String fileId,
    required Uint8List bytes,
    required String extension,
    required String sessionUserId,
  }) async {
    final user = Role.user(sessionUserId);
    try {
      await _storage.createFile(
        bucketId: _bucket,
        fileId: fileId,
        file: InputFile.fromBytes(
          bytes: bytes,
          filename: 'produce.$extension',
        ),
        permissions: [Permission.read(Role.users()), Permission.delete(user)],
      );
    } on AppwriteException catch (e) {
      // A retried upload with the same id is already present.
      if (e.code == 409) return;
      rethrow;
    }
  }

  Future<void> _cleanupNewPhoto(String fileId) async {
    try {
      await _storage.deleteFile(bucketId: _bucket, fileId: fileId);
    } catch (_) {
      // Best-effort cleanup of an orphaned upload.
    }
  }

  Future<void> _deleteOldPhoto(String fileId) async {
    try {
      await _storage.deleteFile(bucketId: _bucket, fileId: fileId);
    } on AppwriteException catch (e) {
      if (e.code != 404) throw const PhotoCleanupFailed();
    }
  }

  models.Row _syntheticRow(String rowId, Map<String, dynamic> data) {
    final now = DateTime.now().toUtc().toIso8601String();
    return models.Row.fromMap({
      r'$id': rowId,
      r'$sequence': rowId,
      r'$tableId': _table,
      r'$databaseId': _db,
      r'$createdAt': now,
      r'$updatedAt': now,
      r'$permissions': const <String>[],
      'data': Map<String, dynamic>.from(data),
    });
  }
}

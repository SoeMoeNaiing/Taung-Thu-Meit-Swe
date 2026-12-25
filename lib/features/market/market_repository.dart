import 'dart:typed_data';

import 'package:appwrite/appwrite.dart';
import 'package:appwrite/models.dart' as models;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/config/appwrite_config.dart';
import '../../core/services/auth/session_provider.dart';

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
  return MarketRepository(currentUserId: ref.watch(currentUserIdProvider));
});
final listingsProvider = FutureProvider.autoDispose(
  (ref) => ref.watch(marketProvider).list(),
);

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
  MarketRepository({this.currentUserId});

  final String? currentUserId;
  // Use only the farmer's session, independent of any legacy API key.
  final _client = Client()
    ..setEndpoint(AppwriteConfig.endpoint)
    ..setProject(AppwriteConfig.projectId);
  late final _tables = TablesDB(_client);
  late final _storage = Storage(_client);
  static const _db = AppwriteConfig.databaseId,
      _table = 'produce_listings',
      _bucket = AppwriteConfig.shopsBucketId;
  String? _uid;

  String? get _farmerUserId {
    final id = currentUserId?.trim();
    if (id == null || id.isEmpty || id == kFallbackGuestUserId) return null;
    return id;
  }

  Future<String> _session() async {
    final account = Account(_client);
    try {
      return _uid = (await account.get()).$id;
    } on AppwriteException catch (e) {
      if (e.code != 401) rethrow;
      return _uid = (await account.createAnonymousSession()).userId;
    }
  }

  bool owns(models.Row row) =>
      isListingOwnedBy(row, currentUserId: currentUserId, sessionUserId: _uid);

  Future<List<models.Row>> list() async {
    await _session();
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
  Future<MarketPage> listPage({String? cursor, int limit = 12}) async {
    if (limit < 1 || limit > 100) {
      throw ArgumentError.value(limit, 'limit', 'Must be 1..100');
    }
    await _session();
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

  Future<Uint8List> photo(String id) async {
    await _session();
    return _storage.getFileView(bucketId: _bucket, fileId: id);
  }

  Future<void> save(
    Uint8List? bytes,
    String extension,
    Map<String, dynamic> data, {
    models.Row? existing,
  }) async {
    final user = Role.user(await _session());
    if (existing != null && !owns(existing)) {
      throw StateError('Only the seller can edit this listing.');
    }
    final payload = <String, dynamic>{
      ...data,
      if (_farmerUserId != null) 'owner_user_id': _farmerUserId,
    };
    final id = existing?.$id ?? ID.unique();
    final newPhoto = existing == null ? id : ID.unique();
    if (bytes != null) {
      await _storage.createFile(
        bucketId: _bucket,
        fileId: newPhoto,
        file: InputFile.fromBytes(bytes: bytes, filename: 'produce.$extension'),
        permissions: [Permission.read(Role.users()), Permission.delete(user)],
      );
    } else if (existing == null) {
      throw ArgumentError('Missing listing photo');
    }
    try {
      if (existing == null) {
        await _tables.createRow(
          databaseId: _db,
          tableId: _table,
          rowId: id,
          data: payload,
          permissions: [
            Permission.read(Role.users()),
            Permission.update(user),
            Permission.delete(user),
          ],
        );
      } else {
        await _tables.updateRow(
          databaseId: _db,
          tableId: _table,
          rowId: id,
          data: {...payload, if (bytes != null) 'photo_id': newPhoto},
        );
      }
    } on AppwriteException catch (e) {
      // An ambiguous timeout may have committed the row.
      if (bytes != null && (e.code ?? 0) >= 400 && e.code! < 500) {
        await _storage.deleteFile(bucketId: _bucket, fileId: newPhoto);
      }
      rethrow;
    }
    if (existing != null && bytes != null) await _deleteOldPhoto(existing);
  }

  Future<void> _deleteOldPhoto(models.Row row) async {
    try {
      await _storage.deleteFile(bucketId: _bucket, fileId: listingPhoto(row));
    } on AppwriteException catch (e) {
      if (e.code != 404) throw const PhotoCleanupFailed();
    }
  }

  Future<void> remove(models.Row row) async {
    await _session();
    if (!owns(row)) {
      throw StateError('Only the seller can delete this listing.');
    }
    await _tables.deleteRow(databaseId: _db, tableId: _table, rowId: row.$id);
    await _deleteOldPhoto(row);
  }
}

class PhotoCleanupFailed implements Exception {
  const PhotoCleanupFailed();
}

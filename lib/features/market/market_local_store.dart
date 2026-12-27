import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:appwrite/models.dart' as models;
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

typedef MarketPhotoDirResolver = Future<Directory> Function();

/// One local market change waiting to reach Appwrite.
class MarketPendingOp {
  const MarketPendingOp({
    required this.kind,
    required this.id,
    required this.owner,
    required this.data,
    required this.createdAt,
    required this.updatedAt,
    this.photoId,
    this.extension,
    this.oldPhotoId,
  });

  /// One of `create`, `update`, `delete`.
  final String kind;
  final String id;
  final String owner;
  final Map<String, dynamic> data;
  final String? photoId;
  final String? extension;
  final String? oldPhotoId;
  final String createdAt;
  final String updatedAt;

  bool get isCreate => kind == 'create';
  bool get isUpdate => kind == 'update';
  bool get isDelete => kind == 'delete';

  MarketPendingOp copyWith({
    String? kind,
    String? id,
    String? owner,
    Map<String, dynamic>? data,
    String? photoId,
    bool clearPhotoId = false,
    String? extension,
    bool clearExtension = false,
    String? oldPhotoId,
    bool clearOldPhotoId = false,
    String? createdAt,
    String? updatedAt,
  }) {
    return MarketPendingOp(
      kind: kind ?? this.kind,
      id: id ?? this.id,
      owner: owner ?? this.owner,
      data: data ?? this.data,
      photoId: clearPhotoId ? null : (photoId ?? this.photoId),
      extension: clearExtension ? null : (extension ?? this.extension),
      oldPhotoId: clearOldPhotoId ? null : (oldPhotoId ?? this.oldPhotoId),
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  factory MarketPendingOp.fromJson(Map<String, dynamic> json) {
    final rawData = json['data'];
    final data = rawData is Map
        ? (Map<String, dynamic>.from(rawData)..remove('_pending'))
        : <String, dynamic>{};
    String? optionalString(String key) {
      final value = json[key];
      if (value is! String) return null;
      final trimmed = value.trim();
      return trimmed.isEmpty ? null : trimmed;
    }

    return MarketPendingOp(
      kind: (json['kind'] as String?) ?? 'create',
      id: (json['id'] as String?) ?? '',
      owner: (json['owner'] as String?) ?? '',
      data: data,
      photoId: optionalString('photoId'),
      extension: optionalString('extension'),
      oldPhotoId: optionalString('oldPhotoId'),
      createdAt: (json['createdAt'] as String?) ?? '',
      updatedAt: (json['updatedAt'] as String?) ?? '',
    );
  }

  Map<String, dynamic> toJson() => {
    'kind': kind,
    'id': id,
    'owner': owner,
    'data': data,
    if (photoId != null && photoId!.isNotEmpty) 'photoId': photoId,
    if (extension != null && extension!.isNotEmpty) 'extension': extension,
    if (oldPhotoId != null && oldPhotoId!.isNotEmpty) 'oldPhotoId': oldPhotoId,
    'createdAt': createdAt,
    'updatedAt': updatedAt,
  };
}

/// Local cache of server listings, pending market operations and local photo
/// copies so the market can still be browsed and edited offline.
class MarketLocalStore {
  factory MarketLocalStore({
    required SharedPreferences prefs,
    Directory? photoDir,
    MarketPhotoDirResolver? photoDirResolver,
  }) =>
      MarketLocalStore._(prefs, photoDir, photoDirResolver ?? _defaultPhotoDir);

  MarketLocalStore._(this.prefs, this._photoDir, this._photoDirResolver);

  final SharedPreferences prefs;
  final Directory? _photoDir;
  final MarketPhotoDirResolver _photoDirResolver;

  static const String cacheKey = 'market_listings_cache_v1';
  static const String pendingKey = 'market_pending_ops_v1';

  Future<Directory>? _resolvedPhotoDir;

  static Future<Directory> _defaultPhotoDir() async {
    final base = await getApplicationDocumentsDirectory();
    return Directory(p.join(base.path, 'market_photos'));
  }

  Future<Directory> _dir() async {
    final direct = _photoDir;
    if (direct != null) {
      if (!await direct.exists()) await direct.create(recursive: true);
      return direct;
    }
    final dir = await (_resolvedPhotoDir ??= _photoDirResolver());
    if (!await dir.exists()) await dir.create(recursive: true);
    return dir;
  }

  String _photoFileName(String id) {
    final safe = id.replaceAll(RegExp(r'[^A-Za-z0-9_-]'), '_');
    return '$safe.photo';
  }

  Future<Uint8List?> readPhoto(String id) async {
    try {
      final dir = await _dir();
      final file = File(p.join(dir.path, _photoFileName(id)));
      if (!await file.exists()) return null;
      return await file.readAsBytes();
    } catch (_) {
      return null;
    }
  }

  Future<void> writePhoto(String id, Uint8List bytes) async {
    final dir = await _dir();
    final target = File(p.join(dir.path, _photoFileName(id)));
    final temp = File('${target.path}.tmp');
    await temp.writeAsBytes(bytes, flush: true);
    await temp.rename(target.path);
  }

  Future<void> deletePhoto(String id) async {
    try {
      final dir = await _dir();
      final file = File(p.join(dir.path, _photoFileName(id)));
      if (await file.exists()) await file.delete();
    } catch (_) {
      // Photo cleanup is best effort.
    }
  }

  // ── Server cache ─────────────────────────────────────────

  List<models.Row> readCache() {
    try {
      final raw = prefs.getString(cacheKey);
      if (raw == null || raw.isEmpty) return const <models.Row>[];
      final decoded = jsonDecode(raw);
      if (decoded is! List) return const <models.Row>[];
      final rows = <models.Row>[];
      for (final item in decoded) {
        if (item is! Map) continue;
        try {
          rows.add(_rowFromMap(Map<String, dynamic>.from(item)));
        } catch (_) {
          // Ignore corrupt cache entries.
        }
      }
      return rows;
    } catch (_) {
      return const <models.Row>[];
    }
  }

  Future<void> writeCache(List<models.Row> rows) async {
    try {
      await prefs.setString(
        cacheKey,
        jsonEncode(rows.map(_rowToMap).toList(growable: false)),
      );
    } catch (_) {}
  }

  Future<void> upsertCache(models.Row row) async {
    final rows = List<models.Row>.of(readCache());
    final index = rows.indexWhere((item) => item.$id == row.$id);
    if (index >= 0) {
      rows[index] = row;
    } else {
      rows.insert(0, row);
    }
    await writeCache(rows);
  }

  Future<void> removeFromCache(String id) async {
    final rows = List<models.Row>.of(readCache())
      ..removeWhere((row) => row.$id == id);
    await writeCache(rows);
  }

  models.Row _rowFromMap(Map<String, dynamic> map) {
    final rawData = map['data'];
    final data = rawData is Map
        ? Map<String, dynamic>.from(rawData)
        : <String, dynamic>{};
    return models.Row.fromMap({...map, 'data': data});
  }

  Map<String, dynamic> _rowToMap(models.Row row) => {
    r'$id': row.$id,
    r'$sequence': row.$sequence,
    r'$tableId': row.$tableId,
    r'$databaseId': row.$databaseId,
    r'$createdAt': row.$createdAt,
    r'$updatedAt': row.$updatedAt,
    r'$permissions': row.$permissions,
    'data': Map<String, dynamic>.from(row.data),
  };

  // ── Pending operations ───────────────────────────────────

  List<MarketPendingOp> readPending() {
    try {
      final raw = prefs.getString(pendingKey);
      if (raw == null || raw.isEmpty) return const <MarketPendingOp>[];
      final decoded = jsonDecode(raw);
      if (decoded is! List) return const <MarketPendingOp>[];
      final ops = <MarketPendingOp>[];
      for (final item in decoded) {
        if (item is! Map) continue;
        try {
          ops.add(MarketPendingOp.fromJson(Map<String, dynamic>.from(item)));
        } catch (_) {
          // Ignore corrupt pending entries.
        }
      }
      return ops;
    } catch (_) {
      return const <MarketPendingOp>[];
    }
  }

  Future<void> writePending(List<MarketPendingOp> ops) async {
    try {
      await prefs.setString(
        pendingKey,
        jsonEncode(ops.map((op) => op.toJson()).toList(growable: false)),
      );
    } catch (_) {}
  }

  MarketPendingOp? pendingFor(String id) {
    for (final op in readPending()) {
      if (op.id == id) return op;
    }
    return null;
  }

  Future<void> upsertPending(MarketPendingOp op) async {
    final ops = List<MarketPendingOp>.of(readPending());
    final index = ops.indexWhere((item) => item.id == op.id);
    if (index >= 0) {
      ops[index] = op;
    } else {
      ops.add(op);
    }
    await writePending(ops);
  }

  Future<void> removePending(String id) async {
    final ops = List<MarketPendingOp>.of(readPending())
      ..removeWhere((op) => op.id == id);
    await writePending(ops);
  }
}

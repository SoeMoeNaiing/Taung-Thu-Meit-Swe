import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../i18n/shared_preferences_provider.dart';
import '../backend/agrilink_public_api.dart';
import '../backend/public_api_models.dart';
import 'knowledge_search.dart';

class KnowledgeSyncResult {
  const KnowledgeSyncResult({
    required this.version,
    required this.documentCount,
    required this.updated,
    required this.offline,
  });

  final int version;
  final int documentCount;
  final bool updated;
  final bool offline;
}

class _KnowledgeCache {
  const _KnowledgeCache({required this.version, required this.documents});

  final int version;
  final List<PublicKnowledgeDocument> documents;

  bool get isEmpty => documents.isEmpty;
}

/// Keeps a local copy of published `knowledge_documents` and their current-run
/// chunks so disease scans can still cite grounded advice offline. Online
/// searches go to the public Function route first and enrich the cache with
/// returned hits; failures fall back to local lexical retrieval.
class KnowledgeRepository {
  KnowledgeRepository({
    required this.api,
    required this.prefs,
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now;

  static const String cacheKey = 'knowledge_cache_v2';
  static const String legacyCacheKey = 'knowledge_cache_v1';
  static const int _maxChangePages = 100;
  static const int _maxDocumentPages = 40;

  final AgrilinkPublicApi api;
  final SharedPreferences prefs;
  final DateTime Function() _clock;

  Future<KnowledgeSyncResult>? _inFlightSync;

  /// Synchronises published knowledge using the manifest/change-feed protocol.
  /// The same sync is shared by concurrent callers so a screen warm-up and a
  /// scan cannot race each other.
  Future<KnowledgeSyncResult> syncIfNeeded({bool force = false}) {
    final existing = _inFlightSync;
    if (existing != null) return existing;
    final future = _sync(force: force);
    _inFlightSync = future;
    future.whenComplete(() {
      if (identical(_inFlightSync, future)) _inFlightSync = null;
    });
    return future;
  }

  Future<KnowledgeSyncResult> _sync({required bool force}) async {
    final cached = _readCache();
    KnowledgeManifest manifest;
    try {
      manifest = await api.knowledgeManifest();
    } catch (_) {
      return KnowledgeSyncResult(
        version: cached.version,
        documentCount: cached.documents.length,
        updated: false,
        offline: true,
      );
    }

    if (!force && manifest.version <= cached.version) {
      return KnowledgeSyncResult(
        version: cached.version,
        documentCount: cached.documents.length,
        updated: false,
        offline: false,
      );
    }

    final rebuild =
        force ||
        cached.version == 0 ||
        cached.documents.isEmpty ||
        manifest.version < cached.version;
    final docsById = <String, PublicKnowledgeDocument>{
      if (!rebuild)
        for (final entry in cached.documents) entry.document.id: entry,
    };
    var cursor = rebuild ? 0 : cached.version;
    var lastApplied = rebuild ? 0 : cached.version;
    var offline = false;

    try {
      for (var pageIndex = 0; pageIndex < _maxChangePages; pageIndex++) {
        final page = await api.knowledgeChanges(
          after: cursor,
          until: manifest.version,
        );
        for (final change in page.rows) {
          if (change.version <= cursor) continue;
          final action = change.action.trim().toLowerCase();
          if (action == 'publish' ||
              action == 'update' ||
              action == 'republish') {
            if (change.documentId.isEmpty) {
              cursor = change.version;
              lastApplied = cursor;
              continue;
            }
            final document = await _fetchDocument(change.documentId);
            if (document.document.id.isNotEmpty) {
              docsById[document.document.id] = document;
            }
          } else if (action == 'archive' ||
              action == 'unpublish' ||
              action == 'delete' ||
              action == 'remove') {
            docsById.remove(change.documentId);
          }
          cursor = change.version;
          lastApplied = cursor;
        }
        if (page.next > cursor) {
          cursor = page.next;
          lastApplied = cursor;
        }
        if (!page.hasMore || page.rows.isEmpty) break;
      }
    } catch (_) {
      offline = true;
    }

    if (offline) {
      // Persist whatever prefix of the change feed was applied so the next
      // attempt resumes instead of starting over. When rebuilding from zero
      // and nothing was applied yet, keep the previous snapshot untouched.
      final shouldWrite = rebuild
          ? lastApplied > 0
          : lastApplied > cached.version;
      if (shouldWrite) {
        await _writeCache(lastApplied, docsById.values.toList(growable: false));
      }
      return KnowledgeSyncResult(
        version: shouldWrite ? lastApplied : cached.version,
        documentCount: shouldWrite ? docsById.length : cached.documents.length,
        updated: shouldWrite,
        offline: true,
      );
    }

    final documents = docsById.values.toList(growable: false)
      ..sort((a, b) => a.document.id.compareTo(b.document.id));
    await _writeCache(manifest.version, documents);
    return KnowledgeSyncResult(
      version: manifest.version,
      documentCount: documents.length,
      updated: true,
      offline: false,
    );
  }

  Future<PublicKnowledgeDocument> _fetchDocument(String documentId) async {
    final chunksById = <String, KnowledgeChunk>{};
    KnowledgeDocumentInfo? info;
    String? next;
    var previous = '';
    for (var pageIndex = 0; pageIndex < _maxDocumentPages; pageIndex++) {
      final page = await api.knowledgeDocument(documentId, cursor: next);
      if (page.document.id.isNotEmpty) info = page.document;
      for (final chunk in page.chunks) {
        if (hasCorruptedKnowledgeText(chunk.text)) continue;
        final key = chunk.id.isNotEmpty
            ? chunk.id
            : '${chunk.position}:${chunk.text.hashCode}';
        chunksById[key] = chunk;
      }
      next = page.nextCursor;
      if (next == null || next.isEmpty || next == previous) break;
      previous = next;
    }
    final chunks = chunksById.values.toList(growable: false)
      ..sort((a, b) {
        final byPosition = a.position.compareTo(b.position);
        return byPosition != 0 ? byPosition : a.id.compareTo(b.id);
      });
    return PublicKnowledgeDocument(
      document:
          info ??
          KnowledgeDocumentInfo(id: documentId, title: '', category: ''),
      chunks: chunks,
    );
  }

  /// Online-first search with offline lexical fallback over cached documents.
  /// Successful hits also enrich the local cache so later offline scans have
  /// evidence even before a full sync finishes.
  Future<KnowledgeSearchResult> search({
    String query = '',
    String? cropType,
    String? category,
    int limit = 5,
    Duration timeout = const Duration(seconds: 15),
  }) async {
    try {
      final result = await api
          .searchKnowledge(
            query: query,
            cropType: cropType,
            category: category,
            limit: limit,
          )
          .timeout(timeout);
      final cleanHits = result.hits
          .where(
            (hit) =>
                !hasCorruptedKnowledgeText(hit.snippet) &&
                !hasCorruptedKnowledgeText(hit.chunk.text),
          )
          .toList(growable: false);
      await _upsertHits(cleanHits);
      return KnowledgeSearchResult(
        query: result.query,
        hits: cleanHits,
        version: result.version,
        fromCache: result.fromCache,
      );
    } catch (_) {
      return cachedSearch(
        query: query,
        cropType: cropType,
        category: category,
        limit: limit,
      );
    }
  }

  /// Searches only the cached snapshot without touching the network.
  KnowledgeSearchResult cachedSearch({
    String query = '',
    String? cropType,
    String? category,
    int limit = 5,
  }) {
    final cache = _readCache();
    final hits = searchCachedKnowledge(
      documents: cache.documents,
      query: query,
      cropType: cropType,
      category: category,
      limit: limit,
    );
    return KnowledgeSearchResult(
      query: query.trim(),
      hits: hits,
      version: cache.version,
      fromCache: true,
    );
  }

  List<PublicKnowledgeDocument> cachedDocuments() => _readCache().documents;

  int get cachedVersion => _readCache().version;

  Future<void> _upsertHits(List<KnowledgeSearchHit> hits) async {
    if (hits.isEmpty) return;
    final cache = _readCache();
    final byId = <String, PublicKnowledgeDocument>{
      for (final entry in cache.documents) entry.document.id: entry,
    };
    var changed = false;
    for (final hit in hits) {
      final documentId = hit.document.id;
      if (documentId.isEmpty) continue;
      final chunk = hit.chunk;
      final hasText =
          chunk.text.trim().isNotEmpty &&
          !hasCorruptedKnowledgeText(chunk.text);
      final existing = byId[documentId];
      if (existing == null) {
        if (!hasText) continue;
        byId[documentId] = PublicKnowledgeDocument(
          document: hit.document,
          chunks: [chunk],
        );
        changed = true;
        continue;
      }
      final existingRun = existing.document.processingRunId;
      final hitRun = hit.document.processingRunId;
      if (existingRun != null &&
          hitRun != null &&
          existingRun != hitRun &&
          existing.document.version > hit.document.version) {
        continue;
      }
      final document = hit.document.version >= existing.document.version
          ? hit.document
          : existing.document;
      final chunks = [...existing.chunks];
      if (hasText) {
        final index = chunk.id.isEmpty
            ? chunks.indexWhere((c) => c.position == chunk.position)
            : chunks.indexWhere((c) => c.id == chunk.id);
        if (index >= 0) {
          chunks[index] = chunk;
        } else {
          chunks.add(chunk);
        }
        chunks.sort((a, b) {
          final byPosition = a.position.compareTo(b.position);
          return byPosition != 0 ? byPosition : a.id.compareTo(b.id);
        });
      }
      byId[documentId] = PublicKnowledgeDocument(
        document: document,
        chunks: chunks,
      );
      changed = true;
    }
    if (!changed) return;
    await _writeCache(cache.version, byId.values.toList(growable: false));
  }

  _KnowledgeCache _readCache() {
    final raw = prefs.getString(cacheKey);
    if (raw == null || raw.trim().isEmpty) {
      return const _KnowledgeCache(version: 0, documents: []);
    }
    try {
      final decoded = jsonDecode(raw);
      if (decoded is List) {
        final documents = _parseDocuments(decoded);
        return _KnowledgeCache(version: 0, documents: documents);
      }
      if (decoded is! Map) {
        return const _KnowledgeCache(version: 0, documents: []);
      }
      final map = Map<String, dynamic>.from(decoded);
      final version = _toInt(map['version']);
      final documents = _parseDocuments(map['documents']);
      return _KnowledgeCache(version: version, documents: documents);
    } catch (_) {
      return const _KnowledgeCache(version: 0, documents: []);
    }
  }

  List<PublicKnowledgeDocument> _parseDocuments(dynamic raw) {
    if (raw is! List) return const [];
    final documents = <PublicKnowledgeDocument>[];
    for (final entry in raw.whereType<Map>()) {
      try {
        final document = PublicKnowledgeDocument.fromJson(
          Map<String, dynamic>.from(entry),
        );
        if (document.document.id.isEmpty) continue;
        documents.add(
          PublicKnowledgeDocument(
            document: document.document,
            chunks: document.chunks
                .where(
                  (chunk) =>
                      chunk.text.trim().isNotEmpty &&
                      !hasCorruptedKnowledgeText(chunk.text),
                )
                .toList(growable: false),
          ),
        );
      } catch (_) {
        // Skip a single malformed cached document instead of dropping all.
      }
    }
    return documents;
  }

  Future<void> _writeCache(
    int version,
    List<PublicKnowledgeDocument> documents,
  ) async {
    try {
      final payload = {
        'version': version,
        'savedAt': _clock().toUtc().toIso8601String(),
        'documents': [
          for (final entry in documents)
            PublicKnowledgeDocument(
              document: entry.document,
              chunks: entry.chunks,
            ).toJson(),
        ],
      };
      await prefs.setString(cacheKey, jsonEncode(payload));
    } catch (_) {
      // Caching is best-effort; a storage failure must not break scans.
    }
  }

  static int _toInt(dynamic value) {
    if (value is int) return value;
    if (value is num) return value.toInt();
    if (value is String) return int.tryParse(value.trim()) ?? 0;
    return 0;
  }
}

final knowledgeRepositoryProvider = Provider<KnowledgeRepository>((ref) {
  return KnowledgeRepository(
    api: ref.watch(agrilinkPublicApiProvider),
    prefs: ref.watch(sharedPreferencesProvider),
  );
});

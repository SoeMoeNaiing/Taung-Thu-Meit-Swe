import 'dart:convert';

import 'package:appwrite/appwrite.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../config/appwrite_config.dart';
import '../../i18n/shared_preferences_provider.dart';
import '../auth/auth_providers.dart';
import 'public_api_models.dart';

/// Network boundary for the public `news_updates` table.
abstract class NewsUpdatesBackend {
  Future<List<NewsUpdate>> listUpdates();
}

/// Reads `news_updates` directly through the Appwrite TablesDB client.
///
/// The table grants `read("any")` so release builds without an API key can
/// load public updates. Writes stay restricted to admin roles.
class AppwriteNewsUpdatesBackend implements NewsUpdatesBackend {
  AppwriteNewsUpdatesBackend(
    this._tables, {
    this.tableId = AppwriteConfig.newsUpdatesTableId,
    this.databaseId = AppwriteConfig.databaseId,
    this.pageSize = 100,
    this.maxPages = 5,
  });

  final TablesDB _tables;
  final String tableId;
  final String databaseId;
  final int pageSize;
  final int maxPages;

  @override
  Future<List<NewsUpdate>> listUpdates() async {
    final updates = <NewsUpdate>[];
    String? cursor;
    for (var pageIndex = 0; pageIndex < maxPages; pageIndex++) {
      final page = await _tables.listRows(
        databaseId: databaseId,
        tableId: tableId,
        queries: [
          Query.orderDesc('publishAt'),
          if (cursor != null) Query.cursorAfter(cursor),
          Query.limit(pageSize),
        ],
      );
      if (page.rows.isEmpty) break;
      for (final row in page.rows) {
        final update = NewsUpdate.fromRow({...row.data, r'$id': row.$id});
        if (update.title.trim().isEmpty && update.body.trim().isEmpty) {
          continue;
        }
        updates.add(update);
      }
      cursor = page.rows.last.$id;
      if (page.rows.length < pageSize) break;
    }
    return updates;
  }
}

/// Fetches active public news updates and keeps the last successful payload
/// cached locally so the news feed still works offline.
class NewsUpdatesRepository {
  NewsUpdatesRepository({
    required this.backend,
    required this.prefs,
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now;

  static const String cacheKey = 'public_news_cache_v1';

  final NewsUpdatesBackend backend;
  final SharedPreferences prefs;
  final DateTime Function() _clock;

  Future<List<NewsUpdate>> fetchActive() async {
    final now = _clock().toUtc();
    try {
      final rows = await backend.listUpdates();
      await _writeCache(rows);
      return _active(rows, now);
    } catch (_) {
      return _active(_readCache(), now);
    }
  }

  List<NewsUpdate> cachedActive() => _active(_readCache(), _clock().toUtc());

  List<NewsUpdate> _active(List<NewsUpdate> rows, DateTime now) {
    final active = rows.where((a) => a.isActiveAt(now)).toList(growable: false);
    active.sort((a, b) {
      final ap = a.publishAt ?? DateTime.fromMillisecondsSinceEpoch(0);
      final bp = b.publishAt ?? DateTime.fromMillisecondsSinceEpoch(0);
      return bp.compareTo(ap);
    });
    return active;
  }

  List<NewsUpdate> _readCache() {
    final raw = prefs.getString(cacheKey);
    if (raw == null || raw.trim().isEmpty) return const [];
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) return const [];
      return decoded
          .whereType<Map>()
          .map((e) => NewsUpdate.fromJson(Map<String, dynamic>.from(e)))
          .toList(growable: false);
    } catch (_) {
      return const [];
    }
  }

  Future<void> _writeCache(List<NewsUpdate> rows) async {
    try {
      await prefs.setString(
        cacheKey,
        jsonEncode([for (final row in rows) row.toJson()]),
      );
    } catch (_) {
      // Best-effort cache; surfacing news must not fail on storage.
    }
  }
}

final newsUpdatesBackendProvider = Provider<NewsUpdatesBackend>((ref) {
  return AppwriteNewsUpdatesBackend(ref.watch(appwriteTablesDbProvider));
});

final newsUpdatesRepositoryProvider = Provider<NewsUpdatesRepository>((ref) {
  return NewsUpdatesRepository(
    backend: ref.watch(newsUpdatesBackendProvider),
    prefs: ref.watch(sharedPreferencesProvider),
  );
});

final newsUpdatesProvider = FutureProvider.autoDispose<List<NewsUpdate>>((ref) {
  return ref.watch(newsUpdatesRepositoryProvider).fetchActive();
});

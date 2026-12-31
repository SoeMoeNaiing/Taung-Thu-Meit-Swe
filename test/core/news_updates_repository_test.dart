import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:taung_thu_meit_swe/core/services/backend/news_repository.dart';
import 'package:taung_thu_meit_swe/core/services/backend/public_api_models.dart';

import '../helpers/fake_tables_db.dart';

class _FakeNewsBackend implements NewsUpdatesBackend {
  _FakeNewsBackend(this.handler);

  Future<List<NewsUpdate>> Function() handler;
  int calls = 0;

  @override
  Future<List<NewsUpdate>> listUpdates() {
    calls++;
    return handler();
  }
}

void main() {
  test('NewsUpdate parses rows and shared window/location helpers work', () {
    final update = NewsUpdate.fromRow({
      r'$id': 'news-1',
      'title': 'Paddy price update',
      'body': 'Market rates moved this week.',
      'category': 'market',
      'townships': '["Taungoo", "တောင်ငူ"]',
      'sourceName': 'Township Agriculture Office',
      'sourceUrl': 'https://example.org/updates/1',
      'publishAt': '2026-12-27T08:00:00.000Z',
      'expiresAt': '2026-12-27T12:00:00.000Z',
      'authorId': 'author-1',
    });

    expect(update.id, 'news-1');
    expect(update.title, 'Paddy price update');
    expect(update.category, 'market');
    expect(update.townships, ['Taungoo', 'တောင်ငူ']);
    expect(update.sourceName, 'Township Agriculture Office');
    expect(update.sourceUrl, 'https://example.org/updates/1');
    expect(update.authorId, 'author-1');

    expect(update.isActiveAt(DateTime.utc(2026, 12, 27, 7, 59)), isFalse);
    expect(update.isActiveAt(DateTime.utc(2026, 12, 27, 8)), isTrue);
    expect(update.isActiveAt(DateTime.utc(2026, 12, 27, 11, 59)), isTrue);
    expect(update.isActiveAt(DateTime.utc(2026, 12, 27, 12)), isFalse);

    expect(update.matchesLocation(const ['taungoo']), isTrue);
    expect(update.matchesLocation(const ['တောင်ငူ အနီး']), isTrue);
    expect(update.matchesLocation(const ['Yangon']), isFalse);

    const unscoped = NewsUpdate(id: 'n2', title: 'General', body: 'All');
    expect(unscoped.matchesLocation(const []), isTrue);
    expect(unscoped.isActiveAt(DateTime.utc(2026, 12, 27)), isTrue);

    const allScoped = NewsUpdate(
      id: 'n3',
      title: 'All',
      body: 'All',
      townships: ['all'],
    );
    expect(allScoped.matchesLocation(const ['Yangon']), isTrue);

    final roundTrip = NewsUpdate.fromJson(update.toJson());
    expect(roundTrip.id, update.id);
    expect(roundTrip.title, update.title);
    expect(roundTrip.body, update.body);
    expect(roundTrip.category, update.category);
    expect(roundTrip.townships, update.townships);
    expect(roundTrip.sourceName, update.sourceName);
    expect(roundTrip.sourceUrl, update.sourceUrl);
    expect(roundTrip.publishAt, update.publishAt);
    expect(roundTrip.expiresAt, update.expiresAt);
    expect(roundTrip.authorId, update.authorId);
  });

  test(
    'fetchActive filters by publish window, sorts newest first and caches',
    () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final now = DateTime.utc(2026, 12, 27, 12);
      final backend = _FakeNewsBackend(
        () async => [
          NewsUpdate(
            id: 'future',
            title: 'Future news',
            body: 'Not yet visible',
            publishAt: DateTime.utc(2026, 12, 28),
          ),
          NewsUpdate(
            id: 'expired',
            title: 'Expired news',
            body: 'Too late',
            expiresAt: DateTime.utc(2026, 12, 27, 11, 59, 59),
          ),
          NewsUpdate(
            id: 'older',
            title: 'Older news',
            body: 'Still active',
            publishAt: DateTime.utc(2026, 12, 25),
          ),
          NewsUpdate(
            id: 'newer',
            title: 'Newer news',
            body: 'Latest active',
            publishAt: DateTime.utc(2026, 12, 26),
          ),
          const NewsUpdate(id: 'always', title: 'Always on', body: 'No window'),
        ],
      );
      final repo = NewsUpdatesRepository(
        backend: backend,
        prefs: prefs,
        clock: () => now,
      );

      final active = await repo.fetchActive();

      expect(active.map((a) => a.id).toList(), ['newer', 'older', 'always']);
      expect(backend.calls, 1);
      final cached = prefs.getString(NewsUpdatesRepository.cacheKey);
      expect(cached, isNotNull);
      expect((jsonDecode(cached!) as List), hasLength(5));
    },
  );

  test('falls back to cache when the network fails', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final now = DateTime.utc(2026, 12, 27, 12);
    final backend = _FakeNewsBackend(
      () async => [
        NewsUpdate(
          id: 'cached',
          title: 'Cached news',
          body: 'Still useful offline',
          publishAt: DateTime.utc(2026, 12, 20),
          expiresAt: DateTime.utc(2026, 12, 30),
        ),
      ],
    );
    final repo = NewsUpdatesRepository(
      backend: backend,
      prefs: prefs,
      clock: () => now,
    );

    final online = await repo.fetchActive();
    expect(online, hasLength(1));

    backend.handler = () async => throw Exception('offline');
    final offline = await repo.fetchActive();
    expect(offline.map((a) => a.id), ['cached']);

    // Cached news still respects its expiry window.
    final later = NewsUpdatesRepository(
      backend: backend,
      prefs: prefs,
      clock: () => DateTime.utc(2026, 12, 31),
    );
    expect(await later.fetchActive(), isEmpty);
    expect(later.cachedActive(), isEmpty);
  });

  test(
    'cachedActive reads persisted JSON and ignores malformed cache',
    () async {
      final now = DateTime.utc(2026, 12, 27, 12);
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final backend = _FakeNewsBackend(() async => throw Exception('offline'));

      await prefs.setString(
        NewsUpdatesRepository.cacheKey,
        jsonEncode([
          NewsUpdate(
            id: 'c1',
            title: 'Cached',
            body: 'Body',
            publishAt: DateTime.utc(2026, 12, 26),
            expiresAt: DateTime.utc(2026, 12, 28),
          ).toJson(),
        ]),
      );
      final repo = NewsUpdatesRepository(
        backend: backend,
        prefs: prefs,
        clock: () => now,
      );
      expect(repo.cachedActive().single.id, 'c1');

      await prefs.setString(NewsUpdatesRepository.cacheKey, '{not-json');
      expect(repo.cachedActive(), isEmpty);

      await prefs.setString(NewsUpdatesRepository.cacheKey, '{"rows":[]}');
      expect(repo.cachedActive(), isEmpty);
    },
  );

  test(
    'AppwriteNewsUpdatesBackend reads news_updates newest first and paginates',
    () async {
      final fake = FakeTablesDB();
      final base = DateTime.utc(2026, 12, 1);
      for (var i = 0; i < 102; i++) {
        fake.seedRow('news_updates', 'n$i', {
          'title': 'Update $i',
          'body': 'Body $i',
          'publishAt': base.add(Duration(hours: i)).toIso8601String(),
        });
      }
      fake.seedRow('news_updates', 'blank', {
        'title': '',
        'body': '',
        'publishAt': base.subtract(const Duration(days: 1)).toIso8601String(),
      });
      final backend = AppwriteNewsUpdatesBackend(fake);

      final updates = await backend.listUpdates();

      expect(updates, hasLength(102));
      expect(updates.first.id, 'n101');
      expect(updates.last.id, 'n0');
      expect(updates.any((u) => u.id == 'blank'), isFalse);
      expect(fake.listCalls, hasLength(2));
      expect(fake.listCalls.first.tableId, 'news_updates');
      final firstQueries = fake.listCalls.first.parsedQueries;
      expect(
        firstQueries,
        contains(
          allOf(
            containsPair('method', 'orderDesc'),
            containsPair('attribute', 'publishAt'),
          ),
        ),
      );
      expect(
        firstQueries,
        contains(
          allOf(containsPair('method', 'limit'), containsPair('values', [100])),
        ),
      );
      expect(
        fake.listCalls[1].parsedQueries,
        contains(
          allOf(
            containsPair('method', 'cursorAfter'),
            containsPair('values', ['n2']),
          ),
        ),
      );
    },
  );
}

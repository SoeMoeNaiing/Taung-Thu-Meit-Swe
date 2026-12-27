import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:taung_thu_meit_swe/core/services/backend/agrilink_public_api.dart';
import 'package:taung_thu_meit_swe/core/services/backend/announcements_repository.dart';
import 'package:taung_thu_meit_swe/core/services/backend/public_api_models.dart';
import 'package:taung_thu_meit_swe/core/services/location/myanmar_locations.dart';

class _MutableTransport implements AgrilinkApiTransport {
  _MutableTransport(this.handler);

  Future<AgrilinkApiResponse> Function(String method, String path) handler;

  @override
  Future<AgrilinkApiResponse> execute({
    required String method,
    required String path,
    Map<String, dynamic>? body,
  }) {
    return handler(method, path);
  }
}

AgrilinkApiResponse _rowsResponse(List<Map<String, dynamic>> rows) {
  return AgrilinkApiResponse(statusCode: 200, body: jsonEncode({'rows': rows}));
}

void main() {
  test(
    'fetchActive filters by publish window and sorts newest first',
    () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final now = DateTime.utc(2026, 12, 27, 12);
      final transport = _MutableTransport((_, _) async {
        return _rowsResponse([
          {
            r'$id': 'future',
            'title': 'Future notice',
            'body': 'Not yet visible',
            'publishAt': '2026-12-28T00:00:00.000Z',
          },
          {
            r'$id': 'expired',
            'title': 'Expired notice',
            'body': 'Too late',
            'expiresAt': '2026-12-27T11:59:59.000Z',
          },
          {
            r'$id': 'older',
            'title': 'Older notice',
            'body': 'Still active',
            'publishAt': '2026-12-25T00:00:00.000Z',
          },
          {
            r'$id': 'newer',
            'title': 'Newer notice',
            'body': 'Latest active',
            'publishAt': '2026-12-26T00:00:00.000Z',
          },
          {r'$id': 'always', 'title': 'Always on', 'body': 'No window'},
        ]);
      });
      final repo = AnnouncementsRepository(
        api: AgrilinkPublicApi(transport),
        prefs: prefs,
        clock: () => now,
      );

      final active = await repo.fetchActive();

      expect(active.map((a) => a.id).toList(), ['newer', 'older', 'always']);
      expect(prefs.getString(AnnouncementsRepository.cacheKey), isNotNull);
    },
  );

  test('falls back to cache when the network fails', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final now = DateTime.utc(2026, 12, 27, 12);
    final transport = _MutableTransport((_, _) async {
      return _rowsResponse([
        {
          r'$id': 'cached',
          'title': 'Cached notice',
          'body': 'Still useful offline',
          'publishAt': '2026-12-20T00:00:00.000Z',
          'expiresAt': '2026-12-30T00:00:00.000Z',
        },
      ]);
    });
    final repo = AnnouncementsRepository(
      api: AgrilinkPublicApi(transport),
      prefs: prefs,
      clock: () => now,
    );

    final online = await repo.fetchActive();
    expect(online, hasLength(1));

    transport.handler = (_, _) async => throw Exception('offline');
    final offline = await repo.fetchActive();
    expect(offline.map((a) => a.id), ['cached']);

    // Cached notices still respect their expiry window.
    final later = AnnouncementsRepository(
      api: AgrilinkPublicApi(transport),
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
      final failing = AgrilinkPublicApi(
        _MutableTransport((_, _) async => throw Exception('offline')),
      );

      await prefs.setString(
        AnnouncementsRepository.cacheKey,
        jsonEncode([
          Announcement(
            id: 'c1',
            title: 'Cached',
            body: 'Body',
            publishAt: DateTime.utc(2026, 12, 26),
            expiresAt: DateTime.utc(2026, 12, 28),
          ).toJson(),
        ]),
      );
      final repo = AnnouncementsRepository(
        api: failing,
        prefs: prefs,
        clock: () => now,
      );
      expect(repo.cachedActive().single.id, 'c1');

      await prefs.setString(AnnouncementsRepository.cacheKey, '{not-json');
      expect(repo.cachedActive(), isEmpty);

      await prefs.setString(AnnouncementsRepository.cacheKey, '{"rows":[]}');
      expect(repo.cachedActive(), isEmpty);
    },
  );

  test(
    'Announcement location matching is township scoped and case tolerant',
    () {
      final scoped = Announcement(
        id: 'a1',
        title: 'Pest alert',
        body: 'Check paddy',
        townships: const ['Taungoo', 'တောင်ငူ'],
      );

      expect(scoped.matchesLocation(const ['taungoo']), isTrue);
      expect(scoped.matchesLocation(const ['တောင်ငူ အနီး']), isTrue);
      expect(scoped.matchesLocation(const ['Yangon']), isFalse);

      const unscoped = Announcement(id: 'a2', title: 'General', body: 'All');
      expect(unscoped.matchesLocation(const []), isTrue);
      expect(unscoped.matchesLocation(const ['Yangon']), isTrue);

      const allScoped = Announcement(
        id: 'a3',
        title: 'All',
        body: 'All',
        townships: ['all'],
      );
      expect(allScoped.matchesLocation(const ['Yangon']), isTrue);
    },
  );

  test('Announcement active window checks publish and expiry boundaries', () {
    final announcement = Announcement(
      id: 'a1',
      title: 'Notice',
      body: 'Body',
      publishAt: DateTime.utc(2026, 12, 27, 8),
      expiresAt: DateTime.utc(2026, 12, 27, 12),
    );

    expect(announcement.isActiveAt(DateTime.utc(2026, 12, 27, 7, 59)), isFalse);
    expect(announcement.isActiveAt(DateTime.utc(2026, 12, 27, 8)), isTrue);
    expect(announcement.isActiveAt(DateTime.utc(2026, 12, 27, 11, 59)), isTrue);
    expect(announcement.isActiveAt(DateTime.utc(2026, 12, 27, 12)), isFalse);
  });

  test(
    'announcementLocationCandidates resolves gazetteer names and place text',
    () {
      const location = FarmLocation(
        lat: 18.94,
        lng: 96.43,
        isGps: false,
        regionId: 'bago',
        townId: 'taungoo',
        placeEn: 'Near Taungoo',
        placeMy: 'တောင်ငူ အနီး',
      );

      final candidates = announcementLocationCandidates(location);

      expect(
        candidates,
        containsAll(['taungoo', 'bago', 'Taungoo', 'တောင်ငူ']),
      );
      expect(candidates, contains('Near Taungoo'));
      expect(candidates, contains('တောင်ငူ အနီး'));
    },
  );
}

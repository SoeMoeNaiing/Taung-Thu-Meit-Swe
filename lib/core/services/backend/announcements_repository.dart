import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../i18n/shared_preferences_provider.dart';
import '../location/myanmar_locations.dart';
import 'agrilink_public_api.dart';
import 'public_api_models.dart';

/// Fetches public announcements and keeps the last successful payload cached
/// locally so the Home notice and the announcements screen still work offline.
class AnnouncementsRepository {
  AnnouncementsRepository({
    required this.api,
    required this.prefs,
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now;

  static const String cacheKey = 'public_announcements_cache_v1';

  final AgrilinkPublicApi api;
  final SharedPreferences prefs;
  final DateTime Function() _clock;

  Future<List<Announcement>> fetchActive() async {
    final now = _clock().toUtc();
    try {
      final rows = await api.announcements();
      await _writeCache(rows);
      return _active(rows, now);
    } catch (_) {
      return _active(_readCache(), now);
    }
  }

  List<Announcement> cachedActive() => _active(_readCache(), _clock().toUtc());

  List<Announcement> _active(List<Announcement> rows, DateTime now) {
    final active = rows.where((a) => a.isActiveAt(now)).toList(growable: false);
    active.sort((a, b) {
      final ap = a.publishAt ?? DateTime.fromMillisecondsSinceEpoch(0);
      final bp = b.publishAt ?? DateTime.fromMillisecondsSinceEpoch(0);
      return bp.compareTo(ap);
    });
    return active;
  }

  List<Announcement> _readCache() {
    final raw = prefs.getString(cacheKey);
    if (raw == null || raw.trim().isEmpty) return const [];
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) return const [];
      return decoded
          .whereType<Map>()
          .map((e) => Announcement.fromJson(Map<String, dynamic>.from(e)))
          .toList(growable: false);
    } catch (_) {
      return const [];
    }
  }

  Future<void> _writeCache(List<Announcement> rows) async {
    try {
      await prefs.setString(
        cacheKey,
        jsonEncode([for (final row in rows) row.toJson()]),
      );
    } catch (_) {
      // Best-effort cache; surfacing announcements must not fail on storage.
    }
  }
}

/// Place names and ids used to match township-scoped announcements.
List<String> announcementLocationCandidates(FarmLocation location) {
  final region = findRegionById(location.regionId);
  final town = region == null ? null : townById(region, location.townId);
  return [
    location.townId ?? '',
    location.regionId ?? '',
    location.placeEn ?? '',
    location.placeMy ?? '',
    town?.nameEn ?? '',
    town?.nameMy ?? '',
    region?.nameEn ?? '',
    region?.nameMy ?? '',
  ];
}

final announcementsRepositoryProvider = Provider<AnnouncementsRepository>((
  ref,
) {
  return AnnouncementsRepository(
    api: ref.watch(agrilinkPublicApiProvider),
    prefs: ref.watch(sharedPreferencesProvider),
  );
});

final announcementsProvider = FutureProvider.autoDispose<List<Announcement>>((
  ref,
) {
  return ref.watch(announcementsRepositoryProvider).fetchActive();
});

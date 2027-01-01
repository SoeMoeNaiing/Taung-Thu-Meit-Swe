import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../i18n/shared_preferences_provider.dart';
import '../auth/session_provider.dart';

const String announcementReadIdsPrefsPrefix = 'announcement_read_ids_v1';

/// Storage key for the announcement ids already read by [userId].
String announcementReadIdsPrefsKey(String userId) {
  final normalized = userId.trim();
  final scope = normalized.isEmpty ? kFallbackGuestUserId : normalized;
  return '${announcementReadIdsPrefsPrefix}_$scope';
}

/// Persists which active official announcements the current user has read.
///
/// The read state is stored per user and survives app restarts. It only keeps
/// ids, so expired notices stop affecting the Home badge automatically when
/// the active announcement list changes.
class AnnouncementReadController extends Notifier<Set<String>> {
  String? _prefsKey;

  @override
  Set<String> build() {
    final userId = ref.watch(currentUserIdProvider);
    final key = announcementReadIdsPrefsKey(userId);
    _prefsKey = key;
    try {
      final prefs = ref.watch(sharedPreferencesProvider);
      final saved = prefs.getStringList(key);
      return Set.unmodifiable(saved ?? const <String>[]);
    } catch (_) {
      return const <String>{};
    }
  }

  /// Marks [ids] as read and updates Home immediately.
  Future<void> markRead(Iterable<String> ids) async {
    final additions = ids
        .map((id) => id.trim())
        .where((id) => id.isNotEmpty)
        .toSet();
    if (additions.isEmpty) return;

    final next = <String>{...state, ...additions};
    if (next.length == state.length) return;
    state = Set.unmodifiable(next);

    try {
      final prefs = _prefs(ref);
      if (prefs == null) return;
      final key =
          _prefsKey ??
          announcementReadIdsPrefsKey(ref.read(currentUserIdProvider));
      final sorted = next.toList()..sort();
      await prefs.setStringList(key, sorted);
    } catch (_) {
      // Read state still clears for this session if storage fails.
    }
  }

  SharedPreferences? _prefs(Ref ref) {
    try {
      return ref.read(sharedPreferencesProvider);
    } catch (_) {
      return null;
    }
  }
}

final announcementReadIdsProvider =
    NotifierProvider<AnnouncementReadController, Set<String>>(
      AnnouncementReadController.new,
    );

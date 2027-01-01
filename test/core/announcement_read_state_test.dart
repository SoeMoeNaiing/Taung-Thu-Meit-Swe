import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:taung_thu_meit_swe/core/i18n/shared_preferences_provider.dart';
import 'package:taung_thu_meit_swe/core/services/auth/session_provider.dart';
import 'package:taung_thu_meit_swe/core/services/backend/announcement_read_state.dart';

void main() {
  test(
    'announcement read state persists per user and ignores blanks',
    () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final container = ProviderContainer(
        overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
      );
      addTearDown(container.dispose);

      expect(container.read(announcementReadIdsProvider), isEmpty);

      await container.read(announcementReadIdsProvider.notifier).markRead([
        '',
        'a1',
        'a2',
        'a1',
      ]);
      expect(container.read(announcementReadIdsProvider), {'a1', 'a2'});
      expect(
        prefs.getStringList(announcementReadIdsPrefsKey(kFallbackGuestUserId)),
        ['a1', 'a2'],
      );

      final restored = ProviderContainer(
        overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
      );
      addTearDown(restored.dispose);
      expect(restored.read(announcementReadIdsProvider), {'a1', 'a2'});

      await restored.read(currentUserIdProvider.notifier).setUserId('user-2');
      expect(restored.read(announcementReadIdsProvider), isEmpty);
      await restored.read(announcementReadIdsProvider.notifier).markRead([
        'b1',
      ]);
      expect(restored.read(announcementReadIdsProvider), {'b1'});
      expect(prefs.getStringList(announcementReadIdsPrefsKey('user-2')), [
        'b1',
      ]);
      expect(
        prefs.getStringList(announcementReadIdsPrefsKey(kFallbackGuestUserId)),
        ['a1', 'a2'],
      );
    },
  );
}

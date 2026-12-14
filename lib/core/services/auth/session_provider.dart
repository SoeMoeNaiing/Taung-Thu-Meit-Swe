import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../i18n/locale_controller.dart';

const String kFallbackGuestUserId = 'local-guest';
const String kUserIdPrefsKey = 'appwrite_user_id';

class CurrentUserIdNotifier extends Notifier<String> {
  @override
  String build() {
    try {
      final prefs = ref.watch(sharedPreferencesProvider);
      final saved = prefs.getString(kUserIdPrefsKey);
      if (saved != null && saved.isNotEmpty) return saved;
    } catch (_) {}
    return kFallbackGuestUserId;
  }

  Future<void> setUserId(String userId) async {
    if (userId.isEmpty) return;
    state = userId;
    try {
      final prefs = ref.read(sharedPreferencesProvider);
      await prefs.setString(kUserIdPrefsKey, userId);
    } catch (_) {}
  }
}

final currentUserIdProvider = NotifierProvider<CurrentUserIdNotifier, String>(
  CurrentUserIdNotifier.new,
);

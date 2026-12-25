import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../features/market/market_local_store.dart';
import '../../i18n/shared_preferences_provider.dart';
import '../auth/session_provider.dart';
import '../disease/scan_history.dart';
import '../shops/shop_order_local_store.dart';
import 'sync_hooks.dart';

/// Number of local changes still waiting to reach Appwrite, excluding notes
/// (which are counted from the live observations stream where needed).
final extraPendingSyncCountProvider = FutureProvider<int>((ref) async {
  ref.watch(syncRevisionProvider);
  final userId = ref.watch(currentUserIdProvider);
  try {
    final prefs = ref.watch(sharedPreferencesProvider);
    var count = isProfileSyncDirty(prefs) ? 1 : 0;
    try {
      count += MarketLocalStore(prefs: prefs).readPending().length;
    } catch (_) {}
    try {
      count += ShopOrderLocalStore(prefs: prefs).readQueue(userId).length;
    } catch (_) {}
    if (userId.isNotEmpty && userId != kFallbackGuestUserId) {
      try {
        count += await ref.watch(scanHistoryProvider).pendingCount(userId);
      } catch (_) {}
    }
    return count;
  } catch (_) {
    return 0;
  }
});

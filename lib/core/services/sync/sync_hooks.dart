import 'dart:async';
import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../i18n/shared_preferences_provider.dart';

/// Which parts of the farmer's local data should be pushed to Appwrite.
class SyncRequest {
  const SyncRequest({
    this.profile = false,
    this.observations = false,
    this.scans = false,
    this.market = false,
    this.orders = false,
  });

  final bool profile;
  final bool observations;
  final bool scans;
  final bool market;
  final bool orders;

  static const SyncRequest none = SyncRequest();
  static const SyncRequest all = SyncRequest(
    profile: true,
    observations: true,
    scans: true,
    market: true,
    orders: true,
  );

  bool get isEmpty =>
      !profile && !observations && !scans && !market && !orders;
  bool get isNotEmpty => !isEmpty;

  SyncRequest merge(SyncRequest other) {
    return SyncRequest(
      profile: profile || other.profile,
      observations: observations || other.observations,
      scans: scans || other.scans,
      market: market || other.market,
      orders: orders || other.orders,
    );
  }
}

typedef SyncRequestListener = void Function(SyncRequest request);

/// Lightweight request bus so local writes can ask the cloud coordinator to
/// sync without every repository depending on the coordinator directly.
class SyncHooks {
  final Set<SyncRequestListener> _listeners = <SyncRequestListener>{};

  void attach(SyncRequestListener listener) {
    _listeners.add(listener);
  }

  void detach(SyncRequestListener listener) {
    _listeners.remove(listener);
  }

  void request(SyncRequest request) {
    if (request.isEmpty) return;
    for (final listener in List<SyncRequestListener>.of(_listeners)) {
      try {
        listener(request);
      } catch (_) {
        // A sync listener must never break the local save path.
      }
    }
  }
}

final syncHooksProvider = Provider<SyncHooks>((ref) => SyncHooks());

class SyncRevisionNotifier extends Notifier<int> {
  @override
  int build() => 0;

  void bump() => state = state + 1;
}

/// Bumped whenever local pending work or cache state changes so pending-count
/// widgets refresh without polling timers.
final syncRevisionProvider = NotifierProvider<SyncRevisionNotifier, int>(
  SyncRevisionNotifier.new,
);

const String kProfileSyncDirtyPrefsKey = 'profile_sync_dirty_v1';

bool isProfileSyncDirty(SharedPreferences prefs) {
  try {
    return prefs.getBool(kProfileSyncDirtyPrefsKey) ?? false;
  } catch (_) {
    return false;
  }
}

Future<void> setProfileSyncDirty(SharedPreferences prefs, bool dirty) async {
  try {
    await prefs.setBool(kProfileSyncDirtyPrefsKey, dirty);
  } catch (_) {}
}

void requestSync(Ref ref, [SyncRequest request = SyncRequest.all]) {
  try {
    ref.read(syncHooksProvider).request(request);
  } catch (_) {}
}

void requestSyncFromWidget(
  WidgetRef ref, [
  SyncRequest request = SyncRequest.all,
]) {
  try {
    ref.read(syncHooksProvider).request(request);
  } catch (_) {}
}

void markProfileChanged(Ref ref, {bool sync = true}) {
  try {
    final prefs = ref.read(sharedPreferencesProvider);
    unawaited(setProfileSyncDirty(prefs, true));
  } catch (_) {}
  try {
    ref.read(syncRevisionProvider.notifier).bump();
  } catch (_) {}
  if (sync) requestSync(ref, const SyncRequest(profile: true));
}

void markProfileChangedFromWidget(WidgetRef ref, {bool sync = true}) {
  try {
    final prefs = ref.read(sharedPreferencesProvider);
    unawaited(setProfileSyncDirty(prefs, true));
  } catch (_) {}
  try {
    ref.read(syncRevisionProvider.notifier).bump();
  } catch (_) {}
  if (sync) {
    requestSyncFromWidget(ref, const SyncRequest(profile: true));
  }
}

/// Stable Appwrite row id for retry-safe writes. Appwrite row ids are limited
/// to 36 characters, so keep the first 32 hex characters of a SHA-256 digest.
String deterministicRowId(String scope, String seed) {
  final digest = sha256.convert(utf8.encode('$scope|$seed')).toString();
  return digest.substring(0, 32);
}

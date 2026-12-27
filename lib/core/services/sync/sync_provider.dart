import 'dart:async';

import 'package:appwrite/appwrite.dart' show ID;
import 'package:flutter/widgets.dart' show Locale;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../features/market/market_repository.dart';
import '../../i18n/locale_controller.dart';
import '../auth/auth_providers.dart';
import '../auth/session_provider.dart';
import '../database/database_providers.dart';
import '../disease/scan_sync_service.dart';
import '../location/location_provider.dart';
import '../recovery/farmer_profile.dart';
import '../recovery/farmer_profile_repository.dart';
import '../recovery/recovery_code_provider.dart';
import '../shops/farmer_phone.dart';
import '../shops/shop_order_repository.dart';
import 'appwrite_observation_sync_service.dart';
import 'farmer_cloud_sync_service.dart';
import 'observation_sync_service.dart';
import 'sync_hooks.dart';

export '../auth/auth_providers.dart' show appwriteTablesDbProvider;

String _deviceIdFor(SharedPreferences prefs) {
  final saved = prefs.getString(kObservationDeviceIdPrefsKey);
  if (saved != null && saved.isNotEmpty) return saved;
  final created = 'dev-${ID.unique()}';
  unawaited(prefs.setString(kObservationDeviceIdPrefsKey, created));
  return created;
}

final observationSyncServiceProvider = Provider<ObservationSyncService>((ref) {
  final prefs = ref.watch(sharedPreferencesProvider);
  return AppwriteObservationSyncService(
    tablesDb: ref.watch(appwriteTablesDbProvider),
    deviceId: _deviceIdFor(prefs),
  );
});

final observationSyncRunnerProvider = Provider<ObservationSyncRunner>((ref) {
  final repository = ref.watch(observationRepositoryProvider);
  final syncService = ref.watch(observationSyncServiceProvider);
  return ObservationSyncRunner(
    repository: repository,
    syncService: syncService,
  );
});

Future<FarmerProfileData> _readLocalProfile(Ref ref, String userId) async {
  final recoveryCode = await ref
      .read(recoveryCodeServiceProvider)
      .getOrCreateRecoveryCode(userId);
  final prefs = ref.read(sharedPreferencesProvider);
  final locale = ref.read(localeControllerProvider);
  final locationState = ref.read(farmLocationControllerProvider);
  final location = locationState.location;
  final hasLocation = locationState.hasCompletedOnboarding;
  final isGps =
      hasLocation &&
      location.isGps &&
      location.lat.isFinite &&
      location.lng.isFinite &&
      location.lat.abs() <= 90 &&
      location.lng.abs() <= 180;

  return FarmerProfileData(
    userId: userId,
    recoveryCode: recoveryCode,
    phone: prefs.getString(kFarmerPhonePrefsKey),
    localeCode: locale.languageCode,
    locationSource: !hasLocation ? '' : (isGps ? 'gps' : 'manual'),
    regionId: hasLocation ? location.regionId : null,
    townId: hasLocation ? location.townId : null,
    latitude: isGps ? location.lat : null,
    longitude: isGps ? location.lng : null,
    placeEn: isGps ? location.placeEn : null,
    placeMy: isGps ? location.placeMy : null,
  );
}

Future<void> _applyRestoredProfile(Ref ref, FarmerProfileData profile) async {
  final prefs = ref.read(sharedPreferencesProvider);
  final phone = profile.phone?.trim() ?? '';
  if (phone.isNotEmpty) {
    await prefs.setString(kFarmerPhonePrefsKey, phone);
  }

  final code = profile.recoveryCode.trim().toUpperCase();
  if (code.length == 6 && profile.userId.isNotEmpty) {
    await ref
        .read(localRecoveryCodeServiceProvider)
        .saveCodeForUser(profile.userId, code);
  }

  final localeCode = profile.localeCode;
  if (localeCode == 'en' || localeCode == 'my') {
    await ref
        .read(localeControllerProvider.notifier)
        .setLocale(Locale(localeCode!), sync: false);
  }

  if (profile.hasLocation) {
    await ref
        .read(farmLocationControllerProvider.notifier)
        .restoreProfile(
          regionId: profile.regionId,
          townId: profile.townId,
          isGps: profile.isGpsLocation,
          latitude: profile.latitude,
          longitude: profile.longitude,
          placeEn: profile.placeEn,
          placeMy: profile.placeMy,
        );
  }
}

final farmerCloudSyncServiceProvider = Provider<FarmerCloudSyncService>((ref) {
  return FarmerCloudSyncService(
    tablesDb: ref.watch(appwriteTablesDbProvider),
    profileRepository: ref.watch(farmerProfileRepositoryProvider),
    observationRepository: ref.watch(observationRepositoryProvider),
    observationSyncService: ref.watch(observationSyncServiceProvider),
    readLocalProfile: (userId) => _readLocalProfile(ref, userId),
    applyRestoredProfile: (profile) => _applyRestoredProfile(ref, profile),
    syncScans: (userId) async {
      await ref.read(scanSyncServiceProvider).syncPending(userId);
    },
    syncMarket: (_) async {
      await ref.read(marketProvider).syncPending();
    },
    syncOrders: (userId) async {
      await ref.read(shopOrderRepositoryProvider).syncPending(userId);
    },
  );
});

/// Serializes background sync requests so concurrent local saves never race
/// multiple full syncs. Automatic requests are ignored until [markStarted] is
/// called by the startup bootstrap; manual syncs always run.
class OfflineSyncCoordinator {
  factory OfflineSyncCoordinator({
    required Ref ref,
    required void Function() onRevision,
  }) => OfflineSyncCoordinator._(ref, onRevision);

  OfflineSyncCoordinator._(this._ref, this._onRevision);

  final Ref _ref;
  final void Function() _onRevision;

  bool _started = false;
  bool _draining = false;
  bool _disposed = false;
  SyncRequest _queuedBeforeStart = SyncRequest.none;
  SyncRequest _next = SyncRequest.none;
  final List<Completer<int>> _followWaiters = <Completer<int>>[];
  List<Completer<int>> _activeWaiters = <Completer<int>>[];
  Future<void>? _drainFuture;

  /// Request bus listener. Pre-start requests are held until [markStarted].
  void handleRequest(SyncRequest request) {
    if (request.isEmpty || _disposed) return;
    if (!_started) {
      _queuedBeforeStart = _queuedBeforeStart.merge(request);
      return;
    }
    _enqueue(request);
  }

  /// Enables automatic syncing and flushes any requests received during
  /// startup. Completes once the flushed batch has been attempted.
  Future<void> markStarted() async {
    if (_started || _disposed) return;
    _started = true;
    final pending = _queuedBeforeStart;
    _queuedBeforeStart = SyncRequest.none;
    if (pending.isEmpty) return;
    _enqueue(pending);
    await _drainFuture;
  }

  /// Called when the app returns to the foreground.
  void onResume() {
    if (!_started || _disposed) return;
    _enqueue(SyncRequest.all);
  }

  /// Manual "Sync now" action. Runs even before startup marks sync started.
  Future<int> syncAllNow() {
    if (_disposed) return Future<int>.value(0);
    final waiter = Completer<int>();
    _followWaiters.add(waiter);
    _next = _next.merge(SyncRequest.all);
    if (!_draining) _startDrain();
    return waiter.future;
  }

  void _enqueue(SyncRequest request) {
    if (request.isEmpty || _disposed) return;
    _next = _next.merge(request);
    if (!_draining) _startDrain();
  }

  void _startDrain() {
    if (_draining || _disposed) return;
    unawaited(_drain());
  }

  Future<void> _drain() async {
    if (_draining || _disposed) return;
    _draining = true;
    final drainCompleter = Completer<void>();
    _drainFuture = drainCompleter.future;
    try {
      while (!_disposed && _next.isNotEmpty) {
        final request = _next;
        _next = SyncRequest.none;
        final waiters = List<Completer<int>>.of(_followWaiters);
        _followWaiters.clear();
        _activeWaiters = waiters;
        var count = 0;
        Object? error;
        StackTrace? stack;
        try {
          count = await _execute(request);
        } catch (e, s) {
          error = e;
          stack = s;
        }
        for (final waiter in waiters) {
          if (waiter.isCompleted) continue;
          if (error != null) {
            waiter.completeError(error, stack);
          } else {
            waiter.complete(count);
          }
        }
        _activeWaiters = <Completer<int>>[];
        _bumpRevision();
      }
      if (_followWaiters.isNotEmpty && _next.isEmpty) {
        final remaining = List<Completer<int>>.of(_followWaiters);
        _followWaiters.clear();
        for (final waiter in remaining) {
          if (!waiter.isCompleted) waiter.complete(0);
        }
      }
    } finally {
      _draining = false;
      if (!drainCompleter.isCompleted) drainCompleter.complete();
      if (!_disposed && _next.isNotEmpty) _startDrain();
    }
  }

  Future<int> _execute(SyncRequest request) async {
    if (_disposed) return 0;
    final userId = _ref.read(currentUserIdProvider);
    if (userId.isEmpty || userId == kFallbackGuestUserId) {
      throw StateError('No farmer identity set up. Please restart the app.');
    }
    final service = _ref.read(farmerCloudSyncServiceProvider);
    if (request.observations) {
      final count = await service.syncNow(userId);
      await _clearProfileDirty();
      return count;
    }

    Object? firstError;
    StackTrace? firstStack;
    Future<void> run(Future<void> Function() action) async {
      try {
        await action();
      } catch (error, stack) {
        firstError ??= error;
        firstStack ??= stack;
      }
    }

    if (request.profile) {
      await run(() async {
        await service.syncProfile(userId);
        await _clearProfileDirty();
      });
    }
    if (request.scans) {
      await run(() async {
        await _ref.read(scanSyncServiceProvider).syncPending(userId);
      });
    }
    if (request.market) {
      await run(() async {
        await _ref.read(marketProvider).syncPending();
      });
    }
    if (request.orders) {
      await run(() async {
        await _ref.read(shopOrderRepositoryProvider).syncPending(userId);
      });
    }
    if (firstError != null) {
      Error.throwWithStackTrace(firstError!, firstStack!);
    }
    return 0;
  }

  Future<void> _clearProfileDirty() async {
    try {
      final prefs = _ref.read(sharedPreferencesProvider);
      await setProfileSyncDirty(prefs, false);
    } catch (_) {}
  }

  void _bumpRevision() {
    try {
      _onRevision();
    } catch (_) {}
  }

  void dispose() {
    _disposed = true;
    final waiters = <Completer<int>>[..._followWaiters, ..._activeWaiters];
    _followWaiters.clear();
    _activeWaiters = <Completer<int>>[];
    for (final waiter in waiters) {
      if (!waiter.isCompleted) waiter.complete(0);
    }
  }
}

final syncCoordinatorProvider = Provider<OfflineSyncCoordinator>((ref) {
  final coordinator = OfflineSyncCoordinator(
    ref: ref,
    onRevision: () {
      try {
        ref.read(syncRevisionProvider.notifier).bump();
      } catch (_) {}
    },
  );
  final hooks = ref.watch(syncHooksProvider);
  void listener(SyncRequest request) => coordinator.handleRequest(request);
  hooks.attach(listener);
  ref.onDispose(() {
    hooks.detach(listener);
    coordinator.dispose();
  });
  return coordinator;
});

/// Best-effort profile registration + sync at app startup. Offline failures
/// are swallowed so the app remains fully usable without a connection.
final farmerCloudBootstrapProvider = FutureProvider<void>((ref) async {
  final coordinator = ref.read(syncCoordinatorProvider);
  try {
    final userId = await ref.watch(farmerIdentityBootstrapProvider.future);
    if (userId.isEmpty || userId == kFallbackGuestUserId) return;
    await ref.read(farmerCloudSyncServiceProvider).syncNow(userId);
    try {
      await setProfileSyncDirty(ref.read(sharedPreferencesProvider), false);
    } catch (_) {}
  } catch (_) {
    // Offline-first: startup cloud registration is best effort.
  } finally {
    if (ref.mounted) {
      try {
        await coordinator.markStarted();
      } catch (_) {}
      try {
        ref.read(syncRevisionProvider.notifier).bump();
      } catch (_) {}
    }
  }
});

class SyncActionController extends AsyncNotifier<int?> {
  @override
  Future<int?> build() async => null;

  Future<int> syncNow() async {
    state = const AsyncLoading<int?>();
    try {
      if (!ref.mounted) return 0;
      final userId = ref.read(currentUserIdProvider);
      if (userId == kFallbackGuestUserId) {
        throw StateError('No farmer identity set up. Please restart the app.');
      }

      final count = await ref.read(syncCoordinatorProvider).syncAllNow();
      if (!ref.mounted) return count;
      state = AsyncData<int?>(count);
      return count;
    } catch (e, stack) {
      if (!ref.mounted) return 0;
      state = AsyncError<int?>(e, stack);
      return 0;
    }
  }
}

final syncActionControllerProvider =
    AsyncNotifierProvider.autoDispose<SyncActionController, int?>(
      SyncActionController.new,
    );

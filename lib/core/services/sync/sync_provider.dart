import 'dart:async';

import 'package:appwrite/appwrite.dart' show ID;
import 'package:flutter/widgets.dart' show Locale;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../i18n/locale_controller.dart';
import '../auth/auth_providers.dart';
import '../auth/session_provider.dart';
import '../database/database_providers.dart';
import '../location/location_provider.dart';
import '../recovery/farmer_profile.dart';
import '../recovery/farmer_profile_repository.dart';
import '../recovery/recovery_code_provider.dart';
import '../shops/farmer_phone.dart';
import 'appwrite_observation_sync_service.dart';
import 'farmer_cloud_sync_service.dart';
import 'observation_sync_service.dart';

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
        .setLocale(Locale(localeCode!));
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
  );
});

/// Best-effort profile registration + sync at app startup. Offline failures
/// are swallowed so the app remains fully usable without a connection.
final farmerCloudBootstrapProvider = FutureProvider<void>((ref) async {
  try {
    final userId = await ref.watch(farmerIdentityBootstrapProvider.future);
    if (userId.isEmpty || userId == kFallbackGuestUserId) return;
    await ref.read(farmerCloudSyncServiceProvider).syncNow(userId);
  } catch (_) {
    // Offline-first: startup cloud registration is best effort.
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

      final service = ref.read(farmerCloudSyncServiceProvider);
      final count = await service.syncNow(userId);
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

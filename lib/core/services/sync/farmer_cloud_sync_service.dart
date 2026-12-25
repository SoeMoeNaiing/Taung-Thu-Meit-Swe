import 'package:appwrite/appwrite.dart';
import 'package:appwrite/models.dart' as models;

import '../../config/appwrite_config.dart';
import '../database/observation_repository.dart';
import '../recovery/farmer_profile.dart';
import '../recovery/farmer_profile_repository.dart';
import 'observation_sync_service.dart';

typedef FarmerLocalProfileReader = Future<FarmerProfileData> Function(
  String userId,
);
typedef FarmerRestoredProfileApplier = Future<void> Function(
  FarmerProfileData profile,
);
typedef FarmerOutboxSyncer = Future<void> Function(String userId);

/// Full cross-device sync for a farmer:
///   profile row (code/location/phone/locale) + observations (push & pull) +
///   local scan / market / order outboxes.
class FarmerCloudSyncService {
  FarmerCloudSyncService({
    required this.tablesDb,
    required this.profileRepository,
    required this.observationRepository,
    required this.observationSyncService,
    required this.readLocalProfile,
    required this.applyRestoredProfile,
    this.syncScans,
    this.syncMarket,
    this.syncOrders,
    this.databaseId = AppwriteConfig.databaseId,
    this.profilesTableId = 'farmer_profiles',
    this.observationsTableId = AppwriteConfig.observationsTableId,
    this.shopOrdersTableId = AppwriteConfig.shopOrdersCollectionId,
  });

  final TablesDB tablesDb;
  final FarmerProfileRepository profileRepository;
  final ObservationRepository observationRepository;
  final ObservationSyncService observationSyncService;
  final FarmerLocalProfileReader readLocalProfile;
  final FarmerRestoredProfileApplier applyRestoredProfile;
  final FarmerOutboxSyncer? syncScans;
  final FarmerOutboxSyncer? syncMarket;
  final FarmerOutboxSyncer? syncOrders;
  final String databaseId;
  final String profilesTableId;
  final String observationsTableId;
  final String shopOrdersTableId;

  /// Uploads the farmer profile (code, phone, locale, location).
  Future<void> syncProfile(String userId) async {
    final profile = await readLocalProfile(userId);
    await profileRepository.upsertProfile(profile);
  }

  /// Upserts the profile, pushes pending observations and pulls cloud notes
  /// into the local Drift database. Returns the number of pushed notes.
  Future<int> syncNow(String userId) async {
    await syncProfile(userId);
    final runner = ObservationSyncRunner(
      repository: observationRepository,
      syncService: observationSyncService,
    );
    final pushed = await runner.syncPendingForUser(userId);
    await pullObservations(userId);
    Object? firstError;
    StackTrace? firstStack;
    Future<void> run(FarmerOutboxSyncer? syncer) async {
      if (syncer == null) return;
      try {
        await syncer(userId);
      } catch (error, stack) {
        firstError ??= error;
        firstStack ??= stack;
      }
    }

    await run(syncScans);
    await run(syncMarket);
    await run(syncOrders);
    if (firstError != null) {
      Error.throwWithStackTrace(firstError!, firstStack!);
    }
    return pushed;
  }

  /// Restores profile fields locally and pulls the farmer's cloud notes.
  Future<bool> restoreFromCloud(String userId) async {
    final row = await profileRepository.findByOwner(userId);
    if (row != null) {
      var profile = FarmerProfileData.fromRow(row);
      if ((profile.phone ?? '').trim().isEmpty) {
        final phone = await _latestOrderPhone(userId);
        if (phone != null) profile = profile.copyWith(phone: phone);
      }
      await applyRestoredProfile(profile);
    }
    await pullObservations(userId);
    return row != null;
  }

  /// Imports the farmer's observations from Appwrite, skipping rows already
  /// present locally. Returns the number of newly inserted local rows.
  Future<int> pullObservations(String userId) async {
    final rows = <models.Row>[];
    String? cursor;
    while (true) {
      final page = await tablesDb.listRows(
        databaseId: databaseId,
        tableId: observationsTableId,
        queries: [
          Query.equal('userId', [userId]),
          Query.orderDesc('updatedAt'),
          Query.limit(100),
          if (cursor != null) Query.cursorAfter(cursor),
        ],
      );
      rows.addAll(page.rows);
      if (page.rows.length < 100) break;
      cursor = page.rows.last.$id;
    }

    final now = DateTime.now().toUtc();
    final inputs = rows
        .map((row) {
          final data = row.data;
          final createdAt =
              DateTime.tryParse((data['createdAt'] as String?) ?? '') ?? now;
          final updatedAt =
              DateTime.tryParse((data['updatedAt'] as String?) ?? '') ??
              createdAt;
          return RemoteObservationInput(
            remoteId: row.$id,
            userId: userId,
            title: (data['title'] as String?) ?? '',
            body: (data['body'] as String?) ?? '',
            cropType: (data['cropType'] as String?) ?? '',
            lat: (data['lat'] as num?)?.toDouble(),
            lng: (data['lng'] as num?)?.toDouble(),
            createdAt: createdAt.toUtc(),
            updatedAt: updatedAt.toUtc(),
          );
        })
        .toList(growable: false);

    return observationRepository.importRemoteObservations(inputs);
  }

  Future<String?> _latestOrderPhone(String userId) async {
    try {
      final result = await tablesDb.listRows(
        databaseId: databaseId,
        tableId: shopOrdersTableId,
        queries: [
          Query.equal('owner_user_id', [userId]),
          Query.orderDesc('created_at'),
          Query.limit(1),
        ],
      );
      if (result.rows.isEmpty) return null;
      final raw = result.rows.first.data['farmer_phone'];
      if (raw is! String) return null;
      final phone = raw.trim();
      return phone.isEmpty ? null : phone;
    } catch (_) {
      return null;
    }
  }
}

import 'package:appwrite/appwrite.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../auth/auth_providers.dart';
import 'disease_detections_repository.dart';
import 'scan_history.dart';

/// Uploads scans that were saved locally while offline (or before startup
/// finished syncing). Each local scan maps to a deterministic Appwrite row id
/// so retries never duplicate a scan.
class ScanSyncService {
  ScanSyncService({required this.tablesDb, this.history = const ScanHistory()});

  final TablesDB tablesDb;
  final ScanHistory history;

  Future<int> syncPending(String userId) async {
    final pending = await history.pendingForUser(userId);
    final repository = DiseaseDetectionsRepository(tablesDb);
    var synced = 0;
    for (final record in pending) {
      final metadata = record.metadata;
      if (metadata == null || !metadata.isPending) continue;
      final imageName = metadata.imageName.trim().isEmpty
          ? 'scan.jpg'
          : metadata.imageName.trim();
      final remoteId = await repository.create(
        detection: record.result,
        userId: userId,
        imageName: imageName,
        localKey: metadata.localKey,
        details: record.details,
      );
      await history.markSynced(userId, metadata.localKey, remoteId: remoteId);
      synced++;
    }
    return synced;
  }
}

final scanSyncServiceProvider = Provider<ScanSyncService>((ref) {
  return ScanSyncService(
    tablesDb: ref.watch(appwriteTablesDbProvider),
    history: ref.watch(scanHistoryProvider),
  );
});

import 'package:appwrite/appwrite.dart';

import '../../config/appwrite_config.dart';
import '../auth/session_provider.dart';
import '../database/app_database.dart';
import 'observation_sync_service.dart';

class AppwriteObservationSyncService implements ObservationSyncService {
  AppwriteObservationSyncService({
    required this.tablesDb,
    this.databaseId = AppwriteConfig.databaseId,
    this.tableId = AppwriteConfig.observationsTableId,
  });

  final TablesDB tablesDb;
  final String databaseId;
  final String tableId;

  @override
  Future<String> pushObservation(Observation observation) async {
    if (observation.userId == kFallbackGuestUserId) {
      throw StateError(
        'Refusing to push guest observation (id=${observation.id}).',
      );
    }

    final now = DateTime.now().toUtc();
    final payload = <String, dynamic>{
      'userId': observation.userId,
      'localId': observation.id,
      'title': observation.title,
      'body': observation.body,
      'cropType': observation.cropType,
      if (observation.lat != null) 'lat': observation.lat,
      if (observation.lng != null) 'lng': observation.lng,
      'createdAt': observation.createdAt.toUtc().toIso8601String(),
      'updatedAt': observation.updatedAt.toUtc().toIso8601String(),
      'syncedAt': now.toIso8601String(),
    };

    final perms = <String>[
      'read("any")',
      'write("any")',
      'update("any")',
      'delete("any")',
    ];

    final row = await tablesDb.createRow(
      databaseId: databaseId,
      tableId: tableId,
      rowId: observation.remoteId ?? ID.unique(),
      data: payload,
      permissions: perms,
    );

    return row.$id;
  }
}

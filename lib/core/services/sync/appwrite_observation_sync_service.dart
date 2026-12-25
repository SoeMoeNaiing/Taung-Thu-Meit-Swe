import 'dart:convert';

import 'package:appwrite/appwrite.dart';
import 'package:crypto/crypto.dart';

import '../../config/appwrite_config.dart';
import '../auth/session_provider.dart';
import '../database/app_database.dart';
import 'observation_sync_service.dart';

const String kObservationDeviceIdPrefsKey = 'farmer_device_id_v1';

class AppwriteObservationSyncService implements ObservationSyncService {
  AppwriteObservationSyncService({
    required this.tablesDb,
    this.databaseId = AppwriteConfig.databaseId,
    this.tableId = AppwriteConfig.observationsTableId,
    this.deviceId,
  });

  final TablesDB tablesDb;
  final String databaseId;
  final String tableId;
  final String? deviceId;

  /// Device-prefixed key so two phones restored to the same farmer profile
  /// never collide on their local observation ids.
  String localKeyFor(Observation observation) {
    final device = (deviceId ?? '').trim();
    return '${device.isEmpty ? 'device' : device}:${observation.id}';
  }

  @override
  Future<String> pushObservation(Observation observation) async {
    if (observation.userId == kFallbackGuestUserId) {
      throw StateError(
        'Refusing to push guest observation (id=${observation.id}).',
      );
    }

    final now = DateTime.now().toUtc();
    final localKey = localKeyFor(observation);
    final payload = <String, dynamic>{
      'userId': observation.userId,
      'localKey': localKey,
      'title': observation.title,
      'body': observation.body,
      'cropType': observation.cropType,
      if (observation.lat != null) 'lat': observation.lat,
      if (observation.lng != null) 'lng': observation.lng,
      'createdAt': observation.createdAt.toUtc().toIso8601String(),
      'updatedAt': observation.updatedAt.toUtc().toIso8601String(),
      'syncedAt': now.toIso8601String(),
    };

    final rowId = observation.remoteId ?? _rowId(observation.userId, localKey);
    try {
      final row = await tablesDb.createRow(
        databaseId: databaseId,
        tableId: tableId,
        rowId: rowId,
        data: payload,
      );
      return row.$id;
    } on AppwriteException catch (error) {
      if (error.code == 409) {
        final existing = await _findExistingRowId(observation.userId, localKey);
        if (existing != null) return existing;
      }
      rethrow;
    }
  }

  String _rowId(String userId, String localKey) => sha256
      .convert(utf8.encode('$userId|$localKey'))
      .toString()
      .substring(0, 32);

  Future<String?> _findExistingRowId(String userId, String localKey) async {
    final result = await tablesDb.listRows(
      databaseId: databaseId,
      tableId: tableId,
      queries: [
        Query.equal('userId', [userId]),
        Query.equal('localKey', [localKey]),
        Query.limit(1),
      ],
    );
    return result.rows.isEmpty ? null : result.rows.first.$id;
  }
}

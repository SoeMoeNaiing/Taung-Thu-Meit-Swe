import 'package:appwrite/appwrite.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../config/appwrite_config.dart';
import '../ai/disease_detector.dart';
import '../auth/auth_providers.dart';
import '../sync/sync_hooks.dart';

class DiseaseDetectionsRepository {
  DiseaseDetectionsRepository(this._tablesDb);
  final TablesDB _tablesDb;

  static const String _table = 'disease_detections';

  Future<String> create({
    required DiseaseDetection detection,
    required String userId,
    required String imageName,
    String? localKey,
  }) async {
    final key = localKey?.trim() ?? '';
    final rowId = key.isEmpty
        ? ID.unique()
        : deterministicRowId('disease_detection', '$userId:$key');
    try {
      final row = await _tablesDb.createRow(
        databaseId: AppwriteConfig.databaseId,
        tableId: _table,
        rowId: rowId,
        data: detection.toAppwriteRow(userId: userId, imageName: imageName),
      );
      return row.$id;
    } on AppwriteException catch (error) {
      // A retried upload with the same deterministic row id is already saved.
      if (error.code == 409) return rowId;
      rethrow;
    }
  }

  Future<List<DiseaseDetection>> listForUser(String userId) async {
    final result = await _tablesDb.listRows(
      databaseId: AppwriteConfig.databaseId,
      tableId: _table,
      queries: [
        Query.equal('userId', [userId]),
        Query.orderDesc('\$createdAt'),
        Query.limit(30),
      ],
    );
    return result.rows
        .map((r) => DiseaseDetection.fromAppwrite(r.data, r.$id))
        .toList();
  }
}

final diseaseDetectionsRepositoryProvider =
    Provider<DiseaseDetectionsRepository>((ref) {
      return DiseaseDetectionsRepository(ref.watch(appwriteTablesDbProvider));
    });

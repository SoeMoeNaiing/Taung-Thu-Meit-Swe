import 'package:appwrite/appwrite.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../config/appwrite_config.dart';
import '../ai/disease_detector.dart';
import '../sync/sync_provider.dart';

class DiseaseDetectionsRepository {
  DiseaseDetectionsRepository(this._tablesDb);
  final TablesDB _tablesDb;

  static const String _table = 'disease_detections';

  Future<String> create({
    required DiseaseDetection detection,
    required String userId,
    required String imageName,
  }) async {
    final row = await _tablesDb.createRow(
      databaseId: AppwriteConfig.databaseId,
      tableId: _table,
      rowId: ID.unique(),
      data: detection.toAppwriteRow(userId: userId, imageName: imageName),
    );
    return row.$id;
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

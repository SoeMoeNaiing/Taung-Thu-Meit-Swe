import 'dart:convert';

import 'package:appwrite/appwrite.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../config/appwrite_config.dart';
import '../ai/disease_detector.dart';
import '../auth/auth_providers.dart';
import '../sync/sync_hooks.dart';
import 'scan_record.dart';
import 'scan_record_details.dart';

class DiseaseDetectionsRepository {
  DiseaseDetectionsRepository(this._tablesDb);
  final TablesDB _tablesDb;

  static const String _table = 'disease_detections';

  Future<String> create({
    required DiseaseDetection detection,
    required String userId,
    required String imageName,
    String? localKey,
    ScanRecordDetails? details,
  }) async {
    final key = localKey?.trim() ?? '';
    final rowId = key.isEmpty
        ? ID.unique()
        : deterministicRowId('disease_detection', '$userId:$key');
    final data = detection.toAppwriteRow(userId: userId, imageName: imageName);
    if (details != null) {
      data['recordDetails'] = jsonEncode(details.toJson());
    }
    try {
      final row = await _tablesDb.createRow(
        databaseId: AppwriteConfig.databaseId,
        tableId: _table,
        rowId: rowId,
        data: data,
      );
      return row.$id;
    } on AppwriteException catch (error) {
      // The deterministic row already exists. Retried uploads and refreshed
      // suggestion snapshots update it in place instead of creating duplicates.
      if (error.code == 409) {
        await _tablesDb.updateRow(
          databaseId: AppwriteConfig.databaseId,
          tableId: _table,
          rowId: rowId,
          data: data,
        );
        return rowId;
      }
      rethrow;
    }
  }

  Future<List<ScanRecord>> listForUser(String userId) async {
    final result = await _tablesDb.listRows(
      databaseId: AppwriteConfig.databaseId,
      tableId: _table,
      queries: [
        Query.equal('userId', [userId]),
        Query.orderDesc('\$createdAt'),
        Query.limit(30),
      ],
    );
    return result.rows.map((r) {
      return ScanRecord(
        DiseaseDetection.fromAppwrite(r.data, r.$id),
        null,
        null,
        ScanRecordDetails.tryParse(r.data['recordDetails']),
      );
    }).toList();
  }
}

final diseaseDetectionsRepositoryProvider =
    Provider<DiseaseDetectionsRepository>((ref) {
      return DiseaseDetectionsRepository(ref.watch(appwriteTablesDbProvider));
    });

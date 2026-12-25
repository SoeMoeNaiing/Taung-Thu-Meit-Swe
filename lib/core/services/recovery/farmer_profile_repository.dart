import 'package:appwrite/appwrite.dart';
import 'package:appwrite/models.dart' as models;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../config/appwrite_config.dart';
import '../auth/auth_providers.dart';
import 'farmer_profile.dart';

/// Reads and writes the per-farmer `farmer_profiles` row in Appwrite.
class FarmerProfileRepository {
  FarmerProfileRepository({
    required this.tablesDb,
    this.databaseId = AppwriteConfig.databaseId,
    this.tableId = 'farmer_profiles',
  });

  final TablesDB tablesDb;
  final String databaseId;
  final String tableId;

  Future<models.Row?> findByOwner(String userId) async {
    final result = await tablesDb.listRows(
      databaseId: databaseId,
      tableId: tableId,
      queries: [
        Query.equal('owner_user_id', [userId]),
        Query.limit(1),
      ],
    );
    return result.rows.isEmpty ? null : result.rows.first;
  }

  Future<models.Row?> findByCode(String code) async {
    final result = await tablesDb.listRows(
      databaseId: databaseId,
      tableId: tableId,
      queries: [
        Query.equal('recovery_code', [code]),
        Query.limit(1),
      ],
    );
    return result.rows.isEmpty ? null : result.rows.first;
  }

  /// Ensures the minimal profile/code record exists without clearing any
  /// existing phone/location fields.
  Future<String> ensureProfile({
    required String userId,
    required String recoveryCode,
  }) async {
    final existing = await findByOwner(userId);
    if (existing != null) return existing.$id;

    try {
      final row = await tablesDb.createRow(
        databaseId: databaseId,
        tableId: tableId,
        rowId: ID.unique(),
        data: {
          'owner_user_id': userId,
          'recovery_code': recoveryCode,
          'owner_token_hash': ownerTokenHash(userId, recoveryCode),
          'updated_at': DateTime.now().toUtc().toIso8601String(),
        },
      );
      return row.$id;
    } on AppwriteException catch (error) {
      if (error.code == 409) {
        final again = await findByOwner(userId);
        if (again != null) return again.$id;
      }
      rethrow;
    }
  }

  /// Creates or updates the full profile row for [profile.userId].
  Future<models.Row> upsertProfile(FarmerProfileData profile) async {
    final data = profile.toAppwriteData();
    final existing = await findByOwner(profile.userId);
    if (existing != null) {
      return tablesDb.updateRow(
        databaseId: databaseId,
        tableId: tableId,
        rowId: existing.$id,
        data: data,
      );
    }

    try {
      return await tablesDb.createRow(
        databaseId: databaseId,
        tableId: tableId,
        rowId: ID.unique(),
        data: data,
      );
    } on AppwriteException catch (error) {
      if (error.code == 409) {
        final again = await findByOwner(profile.userId);
        if (again != null) {
          return tablesDb.updateRow(
            databaseId: databaseId,
            tableId: tableId,
            rowId: again.$id,
            data: data,
          );
        }
      }
      rethrow;
    }
  }
}

final farmerProfileRepositoryProvider = Provider<FarmerProfileRepository>((
  ref,
) {
  return FarmerProfileRepository(tablesDb: ref.watch(appwriteTablesDbProvider));
});

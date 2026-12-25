import 'package:drift/drift.dart';

import 'app_database.dart';
import 'observation_repository.dart';

class DriftObservationRepository implements ObservationRepository {
  DriftObservationRepository(this._db);

  final AppDatabase _db;

  @override
  Future<Observation> createObservation(NewObservationInput input) async {
    final now = DateTime.now().toUtc();
    final companion = ObservationsCompanion.insert(
      userId: input.userId,
      title: input.title,
      body: input.body,
      cropType: input.cropType,
      lat: Value(input.lat),
      lng: Value(input.lng),
      createdAt: now,
      updatedAt: now,
      synced: const Value(false),
    );
    final id = await _db.into(_db.observations).insert(companion);
    return (_db.select(
      _db.observations,
    )..where((tbl) => tbl.id.equals(id))).getSingle();
  }

  @override
  Stream<List<Observation>> watchObservationsForUser(String userId) {
    return (_db.select(_db.observations)
          ..where((tbl) => tbl.userId.equals(userId))
          ..orderBy([
            (tbl) => OrderingTerm.desc(tbl.createdAt),
            (tbl) => OrderingTerm.desc(tbl.id),
          ]))
        .watch();
  }

  @override
  Future<List<Observation>> getObservationsForUser(String userId) {
    return (_db.select(_db.observations)
          ..where((tbl) => tbl.userId.equals(userId))
          ..orderBy([
            (tbl) => OrderingTerm.desc(tbl.createdAt),
            (tbl) => OrderingTerm.desc(tbl.id),
          ]))
        .get();
  }

  @override
  Future<List<Observation>> getUnsyncedObservationsForUser(String userId) {
    return (_db.select(_db.observations)
          ..where((tbl) => tbl.userId.equals(userId) & tbl.synced.equals(false))
          ..orderBy([(tbl) => OrderingTerm.asc(tbl.id)]))
        .get();
  }

  @override
  Future<void> markObservationSynced({
    required int localId,
    required String remoteId,
  }) async {
    await (_db.update(
      _db.observations,
    )..where((tbl) => tbl.id.equals(localId))).write(
      ObservationsCompanion(
        remoteId: Value(remoteId),
        synced: const Value(true),
        updatedAt: Value(DateTime.now().toUtc()),
      ),
    );
  }

  @override
  Future<int> importRemoteObservations(
    List<RemoteObservationInput> rows,
  ) async {
    if (rows.isEmpty) return 0;
    var imported = 0;
    await _db.transaction(() async {
      for (final row in rows) {
        final existing =
            await (_db.select(_db.observations)
                  ..where(
                    (tbl) =>
                        tbl.userId.equals(row.userId) &
                        tbl.remoteId.equals(row.remoteId),
                  )
                  ..limit(1))
                .getSingleOrNull();
        if (existing != null) continue;
        await _db
            .into(_db.observations)
            .insert(
              ObservationsCompanion.insert(
                remoteId: Value(row.remoteId),
                userId: row.userId,
                title: row.title,
                body: row.body,
                cropType: row.cropType,
                lat: Value(row.lat),
                lng: Value(row.lng),
                createdAt: row.createdAt.toUtc(),
                updatedAt: row.updatedAt.toUtc(),
                synced: const Value(true),
              ),
            );
        imported++;
      }
    });
    return imported;
  }

  @override
  Future<int> reassignUser({
    required String fromUserId,
    required String toUserId,
  }) async {
    if (fromUserId == toUserId) return 0;
    final now = DateTime.now().toUtc();
    return (_db.update(
      _db.observations,
    )..where((tbl) => tbl.userId.equals(fromUserId))).write(
      ObservationsCompanion(userId: Value(toUserId), updatedAt: Value(now)),
    );
  }
}

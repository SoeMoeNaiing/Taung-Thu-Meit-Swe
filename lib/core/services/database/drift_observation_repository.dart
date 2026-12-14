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
    final created = await (_db.select(
      _db.observations,
    )..where((tbl) => tbl.id.equals(id))).getSingle();
    return created;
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
}

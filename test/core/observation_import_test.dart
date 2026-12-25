import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taung_thu_meit_swe/core/services/database/app_database.dart';
import 'package:taung_thu_meit_swe/core/services/database/drift_observation_repository.dart';
import 'package:taung_thu_meit_swe/core/services/database/observation_repository.dart';

void main() {
  test(
    'importRemoteObservations inserts once and dedupes by user + remoteId',
    () async {
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      final repo = DriftObservationRepository(db);

      final created = DateTime.utc(2026, 12, 20, 8);
      final updated = DateTime.utc(2026, 12, 21, 9);
      final rows = [
        RemoteObservationInput(
          remoteId: 'remote-1',
          userId: 'farmer-1',
          title: 'Imported A',
          body: 'Body A',
          cropType: 'paddy',
          lat: 18.9,
          lng: 96.4,
          createdAt: created,
          updatedAt: updated,
        ),
        RemoteObservationInput(
          remoteId: 'remote-2',
          userId: 'farmer-1',
          title: 'Imported B',
          body: 'Body B',
          cropType: 'maize',
          createdAt: created,
          updatedAt: created,
        ),
      ];

      expect(await repo.importRemoteObservations(rows), 2);
      expect(await repo.importRemoteObservations(rows), 0);

      final stored = await repo.getObservationsForUser('farmer-1');
      expect(stored, hasLength(2));
      expect(stored.every((o) => o.synced && o.remoteId != null), isTrue);
      final a = stored.firstWhere((o) => o.remoteId == 'remote-1');
      expect(a.title, 'Imported A');
      expect(a.body, 'Body A');
      expect(a.cropType, 'paddy');
      expect(a.lat, 18.9);
      expect(a.lng, 96.4);
      expect(a.createdAt.toUtc(), created);
      expect(a.updatedAt.toUtc(), updated);

      // Same remote id for another user is isolated and inserted separately.
      expect(
        await repo.importRemoteObservations([
          RemoteObservationInput(
            remoteId: 'remote-1',
            userId: 'farmer-2',
            title: 'Other farmer',
            body: 'Same id, different user',
            cropType: 'paddy',
            createdAt: created,
            updatedAt: created,
          ),
        ]),
        1,
      );
      expect(await repo.getObservationsForUser('farmer-2'), hasLength(1));
      expect(await repo.getObservationsForUser('farmer-1'), hasLength(2));
    },
  );

  test('importRemoteObservations returns zero for an empty list', () async {
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    final repo = DriftObservationRepository(db);
    expect(await repo.importRemoteObservations(const []), 0);
  });
}

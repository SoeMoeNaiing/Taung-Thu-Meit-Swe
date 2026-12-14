import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taung_thu_meit_swe/core/services/database/app_database.dart';
import 'package:taung_thu_meit_swe/core/services/database/drift_observation_repository.dart';
import 'package:taung_thu_meit_swe/core/services/database/observation_repository.dart';
import 'package:taung_thu_meit_swe/core/services/sync/observation_sync_service.dart';

class _FailingSyncService implements ObservationSyncService {
  @override
  Future<String> pushObservation(Observation observation) async {
    throw StateError('Simulated offline network error');
  }
}

void main() {
  test(
    'keeps records unsynced when offline, then syncs when connection returns',
    () async {
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      final repo = DriftObservationRepository(db);

      for (var i = 1; i <= 5; i++) {
        await repo.createObservation(
          NewObservationInput(
            userId: 'farmer-offline',
            title: 'Field note $i',
            body: 'Offline observation $i',
            cropType: 'paddy',
          ),
        );
      }

      final offlineRunner = ObservationSyncRunner(
        repository: repo,
        syncService: _FailingSyncService(),
      );
      final offlineSynced = await offlineRunner.syncPendingForUser(
        'farmer-offline',
      );
      expect(offlineSynced, 0);

      final stillPending = await repo.getUnsyncedObservationsForUser(
        'farmer-offline',
      );
      expect(stillPending, hasLength(5));

      final fakeSync = FakeObservationSyncService();
      final onlineRunner = ObservationSyncRunner(
        repository: repo,
        syncService: fakeSync,
      );
      final onlineSynced = await onlineRunner.syncPendingForUser(
        'farmer-offline',
      );
      expect(onlineSynced, 5);
      expect(fakeSync.pushed, hasLength(5));

      final remainingPending = await repo.getUnsyncedObservationsForUser(
        'farmer-offline',
      );
      expect(remainingPending, isEmpty);

      final allRecords = await repo.getObservationsForUser('farmer-offline');
      expect(allRecords.every((r) => r.synced && r.remoteId != null), isTrue);
    },
  );
}

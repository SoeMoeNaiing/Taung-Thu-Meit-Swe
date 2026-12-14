import '../database/app_database.dart';
import '../database/observation_repository.dart';

abstract class ObservationSyncService {
  /// Returns the remote document ID if pushed successfully.
  Future<String> pushObservation(Observation observation);
}

class FakeObservationSyncService implements ObservationSyncService {
  final List<Observation> pushed = [];

  @override
  Future<String> pushObservation(Observation observation) async {
    pushed.add(observation);
    return 'remote_${observation.id}_${observation.userId}';
  }
}

class ObservationSyncRunner {
  ObservationSyncRunner({required this.repository, required this.syncService});

  final ObservationRepository repository;
  final ObservationSyncService syncService;

  Future<int> syncPendingForUser(String userId) async {
    final pending = await repository.getUnsyncedObservationsForUser(userId);
    var syncedCount = 0;

    for (final obs in pending) {
      // Let failures reach the UI; this and later notes remain pending.
      final remoteId = await syncService.pushObservation(obs);
      await repository.markObservationSynced(
        localId: obs.id,
        remoteId: remoteId,
      );
      syncedCount++;
    }

    return syncedCount;
  }
}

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
  ObservationSyncRunner({
    required ObservationRepository repository,
    required ObservationSyncService syncService,
  }) : _repository = repository,
       _syncService = syncService;

  final ObservationRepository _repository;
  final ObservationSyncService _syncService;

  Future<int> syncPendingForUser(String userId) async {
    final pending = await _repository.getUnsyncedObservationsForUser(userId);
    var syncedCount = 0;

    for (final obs in pending) {
      try {
        final remoteId = await _syncService.pushObservation(obs);
        await _repository.markObservationSynced(
          localId: obs.id,
          remoteId: remoteId,
        );
        syncedCount++;
      } catch (_) {
        // Keep unsynced in local DB; stop batch if offline or failing.
        break;
      }
    }

    return syncedCount;
  }
}

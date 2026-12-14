import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../auth/session_provider.dart';
import '../database/database_providers.dart';
import 'observation_sync_service.dart';

final observationSyncServiceProvider = Provider<ObservationSyncService>((ref) {
  return FakeObservationSyncService();
});

final observationSyncRunnerProvider = Provider<ObservationSyncRunner>((ref) {
  final repository = ref.watch(observationRepositoryProvider);
  final syncService = ref.watch(observationSyncServiceProvider);
  return ObservationSyncRunner(
    repository: repository,
    syncService: syncService,
  );
});

class SyncActionController extends AsyncNotifier<int?> {
  @override
  Future<int?> build() async => null;

  Future<int> syncNow() async {
    state = const AsyncLoading<int?>();
    try {
      final userId = ref.read(currentUserIdProvider);
      final runner = ref.read(observationSyncRunnerProvider);
      final count = await runner.syncPendingForUser(userId);
      state = AsyncData<int?>(count);
      return count;
    } catch (e, stack) {
      state = AsyncError<int?>(e, stack);
      return 0;
    }
  }
}

final syncActionControllerProvider =
    AsyncNotifierProvider.autoDispose<SyncActionController, int?>(
      SyncActionController.new,
    );

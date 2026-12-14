import 'package:appwrite/appwrite.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../auth/auth_providers.dart';
import '../auth/session_provider.dart';
import '../database/database_providers.dart';
import 'appwrite_observation_sync_service.dart';
import 'observation_sync_service.dart';

final appwriteTablesDbProvider = Provider<TablesDB>((ref) {
  return TablesDB(ref.watch(appwriteClientProvider));
});

final observationSyncServiceProvider = Provider<ObservationSyncService>((ref) {
  return AppwriteObservationSyncService(
    tablesDb: ref.watch(appwriteTablesDbProvider),
  );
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
      if (!ref.mounted) return 0;
      final userId = ref.read(currentUserIdProvider);
      if (userId == kFallbackGuestUserId) {
        throw StateError('No farmer identity set up. Please restart the app.');
      }

      final runner = ref.read(observationSyncRunnerProvider);
      final count = await runner.syncPendingForUser(userId);
      if (!ref.mounted) return count;
      state = AsyncData<int?>(count);
      return count;
    } catch (e, stack) {
      if (!ref.mounted) return 0;
      state = AsyncError<int?>(e, stack);
      return 0;
    }
  }
}

final syncActionControllerProvider =
    AsyncNotifierProvider.autoDispose<SyncActionController, int?>(
      SyncActionController.new,
    );

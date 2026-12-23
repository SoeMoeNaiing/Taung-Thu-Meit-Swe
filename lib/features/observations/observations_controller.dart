import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/flags/feature_flags.dart';
import '../../core/services/auth/session_provider.dart';
import '../../core/services/database/app_database.dart';
import '../../core/services/database/database_providers.dart';
import '../../core/services/database/observation_repository.dart';

final userObservationsStreamProvider =
    StreamProvider.autoDispose<List<Observation>>((ref) {
      if (!FeatureFlags.observations) {
        return const Stream<List<Observation>>.empty();
      }
      final userId = ref.watch(currentUserIdProvider);
      final repo = ref.watch(observationRepositoryProvider);
      return repo
          .watchObservationsForUser(userId)
          .map(
            (items) => items.where((item) {
              // Hide records from the retired demo button without deleting user data.
              return !(item.title == 'Sample' &&
                  item.cropType == 'rice' &&
                  item.body.startsWith('Created at ') &&
                  DateTime.tryParse(item.body.substring(11)) != null);
            }).toList(),
          );
    });

class ObservationsController extends AsyncNotifier<void> {
  @override
  Future<void> build() async {}

  Future<bool> saveObservation({
    required String title,
    required String body,
    required String cropType,
    double? lat,
    double? lng,
  }) async {
    if (!FeatureFlags.observations) {
      return false;
    }

    final trimmedTitle = title.trim();
    final trimmedBody = body.trim();
    final trimmedCrop = cropType.trim();

    if (trimmedTitle.isEmpty || trimmedBody.isEmpty || trimmedCrop.isEmpty) {
      return false;
    }

    state = const AsyncLoading<void>();
    try {
      final userId = ref.read(currentUserIdProvider);
      final repo = ref.read(observationRepositoryProvider);
      await repo.createObservation(
        NewObservationInput(
          userId: userId,
          title: trimmedTitle,
          body: trimmedBody,
          cropType: trimmedCrop,
          lat: lat,
          lng: lng,
        ),
      );
      if (!ref.mounted) return false;
      state = const AsyncData<void>(null);
      return true;
    } catch (e, stack) {
      if (!ref.mounted) return false;
      state = AsyncError<void>(e, stack);
      return false;
    }
  }
}

final observationsControllerProvider =
    AsyncNotifierProvider.autoDispose<ObservationsController, void>(
      ObservationsController.new,
    );

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/flags/feature_flags.dart';
import '../../core/services/auth/session_provider.dart';
import '../../core/services/database/app_database.dart';
import '../../core/services/database/database_providers.dart';
import '../../core/services/database/observation_repository.dart';
import '../../core/services/sync/sync_hooks.dart';

/// Keeps one live database subscription per repository/user while Riverpod
/// listeners come and go. This avoids repeated query teardown/creation when
/// screens are rebuilt, and replays the latest records to new listeners.
class _SharedObservationFeed {
  _SharedObservationFeed(this._repo, this._userId);

  final ObservationRepository _repo;
  final String _userId;
  final Set<MultiStreamController<List<Observation>>> _listeners = {};
  List<Observation>? _latest;
  bool _started = false;

  late final Stream<List<Observation>> stream = Stream<List<Observation>>.multi(
    (controller) {
      _listeners.add(controller);
      controller.onCancel = () => _listeners.remove(controller);
      _start();
      final latest = _latest;
      if (latest != null) controller.add(latest);
    },
    isBroadcast: true,
  );

  void _start() {
    if (_started) return;
    _started = true;
    _repo
        .watchObservationsForUser(_userId)
        .listen(
          (items) {
            final filtered = items
                .where((item) {
                  // Hide records from the retired demo button without deleting user data.
                  return !(item.title == 'Sample' &&
                      item.cropType == 'rice' &&
                      item.body.startsWith('Created at ') &&
                      DateTime.tryParse(item.body.substring(11)) != null);
                })
                .toList(growable: false);
            _latest = filtered;
            for (final listener in List.of(_listeners)) {
              if (!listener.isClosed) listener.add(filtered);
            }
          },
          onError: (Object error, StackTrace stack) {
            for (final listener in List.of(_listeners)) {
              if (!listener.isClosed) listener.addError(error, stack);
            }
          },
          onDone: () {
            _started = false;
            for (final listener in List.of(_listeners)) {
              if (!listener.isClosed) listener.close();
            }
            _listeners.clear();
          },
        );
  }
}

final Expando<Map<String, _SharedObservationFeed>> _observationFeeds =
    Expando<Map<String, _SharedObservationFeed>>('observationFeeds');

Stream<List<Observation>> _watchObservations(
  ObservationRepository repo,
  String userId,
) {
  final feeds = _observationFeeds[repo] ??= <String, _SharedObservationFeed>{};
  return feeds
      .putIfAbsent(userId, () => _SharedObservationFeed(repo, userId))
      .stream;
}

final userObservationsStreamProvider =
    StreamProvider.autoDispose<List<Observation>>((ref) {
      if (!FeatureFlags.observations) {
        return const Stream<List<Observation>>.empty();
      }
      final userId = ref.watch(currentUserIdProvider);
      final repo = ref.watch(observationRepositoryProvider);
      return _watchObservations(repo, userId);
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
      if (ref.mounted) {
        state = const AsyncData<void>(null);
      }
      requestSync(ref, const SyncRequest(observations: true));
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

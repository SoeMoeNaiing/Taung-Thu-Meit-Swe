import 'app_database.dart';

class NewObservationInput {
  const NewObservationInput({
    required this.userId,
    required this.title,
    required this.body,
    required this.cropType,
    this.lat,
    this.lng,
  });

  final String userId;
  final String title;
  final String body;
  final String cropType;
  final double? lat;
  final double? lng;
}

abstract class ObservationRepository {
  Future<Observation> createObservation(NewObservationInput input);
  Stream<List<Observation>> watchObservationsForUser(String userId);
  Future<List<Observation>> getObservationsForUser(String userId);
  Future<List<Observation>> getUnsyncedObservationsForUser(String userId);
  Future<void> markObservationSynced({
    required int localId,
    required String remoteId,
  });

  /// Imports observations pulled from Appwrite, skipping rows already stored
  /// locally with the same [RemoteObservationInput.remoteId]. Returns how many
  /// new local rows were inserted.
  Future<int> importRemoteObservations(List<RemoteObservationInput> rows);

  /// Re-tags every observation owned by [fromUserId] to [toUserId].
  /// Used when initializing a persistent local farmer ID from `local-guest`.
  Future<int> reassignUser({
    required String fromUserId,
    required String toUserId,
  });
}

class RemoteObservationInput {
  const RemoteObservationInput({
    required this.remoteId,
    required this.userId,
    required this.title,
    required this.body,
    required this.cropType,
    required this.createdAt,
    required this.updatedAt,
    this.lat,
    this.lng,
  });

  final String remoteId;
  final String userId;
  final String title;
  final String body;
  final String cropType;
  final DateTime createdAt;
  final DateTime updatedAt;
  final double? lat;
  final double? lng;
}

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taung_thu_meit_swe/core/services/database/app_database.dart';
import 'package:taung_thu_meit_swe/core/services/database/drift_observation_repository.dart';
import 'package:taung_thu_meit_swe/core/services/database/observation_repository.dart';

void runObservationRepositoryContractTests(
  String name,
  ObservationRepository Function() createRepo,
  Future<void> Function() disposeRepo,
) {
  group('ObservationRepository contract ($name)', () {
    late ObservationRepository repo;

    setUp(() {
      repo = createRepo();
    });

    tearDown(() async {
      await disposeRepo();
    });

    test('persists observations and isolates records by userId', () async {
      await repo.createObservation(
        const NewObservationInput(
          userId: 'user-a',
          title: 'Paddy leaf spots',
          body: 'Small brown spots on lower leaves',
          cropType: 'paddy',
          lat: 18.94,
          lng: 96.43,
        ),
      );

      await repo.createObservation(
        const NewObservationInput(
          userId: 'user-b',
          title: 'Sesame pod check',
          body: 'Healthy pods after rain',
          cropType: 'sesame',
        ),
      );

      final userARecords = await repo.getObservationsForUser('user-a');
      final userBRecords = await repo.getObservationsForUser('user-b');

      expect(userARecords, hasLength(1));
      expect(userARecords.first.title, 'Paddy leaf spots');
      expect(userARecords.first.userId, 'user-a');

      expect(userBRecords, hasLength(1));
      expect(userBRecords.first.title, 'Sesame pod check');
      expect(userBRecords.first.userId, 'user-b');
    });
  });
}

void main() {
  late AppDatabase db;

  runObservationRepositoryContractTests(
    'DriftObservationRepository (in-memory)',
    () {
      db = AppDatabase(NativeDatabase.memory());
      return DriftObservationRepository(db);
    },
    () async {
      await db.close();
    },
  );
}

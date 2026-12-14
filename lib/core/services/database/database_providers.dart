import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app_database.dart';
import 'drift_observation_repository.dart';
import 'observation_repository.dart';

final appDatabaseProvider = Provider<AppDatabase>((ref) {
  final db = AppDatabase();
  ref.onDispose(db.close);
  return db;
});

final observationRepositoryProvider = Provider<ObservationRepository>((ref) {
  final db = ref.watch(appDatabaseProvider);
  return DriftObservationRepository(db);
});

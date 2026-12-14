import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:taung_thu_meit_swe/core/i18n/locale_controller.dart';
import 'package:taung_thu_meit_swe/core/services/auth/auth_providers.dart';
import 'package:taung_thu_meit_swe/core/services/auth/session_provider.dart';
import 'package:taung_thu_meit_swe/core/services/database/app_database.dart';
import 'package:taung_thu_meit_swe/core/services/database/database_providers.dart';
import 'package:taung_thu_meit_swe/core/services/database/drift_observation_repository.dart';
import 'package:taung_thu_meit_swe/core/services/database/observation_repository.dart';

void main() {
  for (final existingId in <String?>[null, 'existing-farmer']) {
    test('initializes offline and preserves identity ($existingId)', () async {
      SharedPreferences.setMockInitialValues({
        if (existingId != null) kUserIdPrefsKey: existingId,
      });
      final prefs = await SharedPreferences.getInstance();
      final db = AppDatabase(NativeDatabase.memory());
      final repo = DriftObservationRepository(db);
      final note = await repo.createObservation(
        const NewObservationInput(
          userId: kFallbackGuestUserId,
          title: 'Offline note',
          body: 'Saved before initialization',
          cropType: 'paddy',
        ),
      );
      final container = ProviderContainer(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          observationRepositoryProvider.overrideWithValue(repo),
          appwriteClientProvider.overrideWith((ref) {
            throw StateError('Identity initialization must not use Appwrite');
          }),
        ],
      );
      addTearDown(() async {
        container.dispose();
        await db.close();
      });

      final farmerId = await container.read(
        farmerIdentityBootstrapProvider.future,
      );
      expect(farmerId, isNot(kFallbackGuestUserId));
      if (existingId != null) expect(farmerId, existingId);
      expect(prefs.getString(kUserIdPrefsKey), farmerId);
      expect(container.read(currentUserIdProvider), farmerId);
      expect((await repo.getObservationsForUser(farmerId)).single.id, note.id);
      expect(await repo.getObservationsForUser(kFallbackGuestUserId), isEmpty);

      // A fresh bootstrap reuses the saved identity and keeps pending notes.
      container.invalidate(farmerIdentityBootstrapProvider);
      expect(
        await container.read(farmerIdentityBootstrapProvider.future),
        farmerId,
      );
      expect(await repo.getUnsyncedObservationsForUser(farmerId), hasLength(1));
    });
  }
}

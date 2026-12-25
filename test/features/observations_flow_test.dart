import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:taung_thu_meit_swe/app.dart';
import 'package:taung_thu_meit_swe/core/i18n/locale_controller.dart';
import 'package:taung_thu_meit_swe/core/services/auth/session_provider.dart';
import 'package:taung_thu_meit_swe/core/services/database/app_database.dart';
import 'package:taung_thu_meit_swe/core/services/database/database_providers.dart';
import 'package:taung_thu_meit_swe/core/services/database/drift_observation_repository.dart';
import 'package:taung_thu_meit_swe/core/services/sync/sync_provider.dart';

class _TestUserIdNotifier extends CurrentUserIdNotifier {
  _TestUserIdNotifier(this._id);
  final String _id;

  @override
  String build() => _id;
}

void main() {
  testWidgets('creates and displays a field observation in-memory', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({'app_locale_code': 'en'});
    final prefs = await SharedPreferences.getInstance();
    final db = AppDatabase(NativeDatabase.memory());

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          currentUserIdProvider.overrideWith(
            () => _TestUserIdNotifier('test-farmer-1'),
          ),
          appDatabaseProvider.overrideWithValue(db),
          observationRepositoryProvider.overrideWithValue(
            DriftObservationRepository(db),
          ),
          farmerCloudBootstrapProvider.overrideWith((ref) async {}),
        ],
        child: const TaungThuMeitSweApp(),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('open_observations_button')));
    await tester.pumpAndSettle();

    await tester.enterText(
      find.byKey(const Key('observation_title_field')),
      'Monsoon paddy check',
    );
    await tester.enterText(
      find.byKey(const Key('observation_crop_field')),
      'paddy',
    );
    await tester.enterText(
      find.byKey(const Key('observation_body_field')),
      'Water level steady in plot 2',
    );
    await tester.tap(find.byKey(const Key('save_observation_button')));
    await tester.pumpAndSettle();

    expect(find.text('Monsoon paddy check'), findsOneWidget);
    expect(find.text('paddy — Water level steady in plot 2'), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
    await db.close();
  });
}

import 'package:appwrite/models.dart' as models;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:taung_thu_meit_swe/app.dart';
import 'package:taung_thu_meit_swe/core/i18n/locale_controller.dart';
import 'package:taung_thu_meit_swe/core/models/weather_snapshot.dart';
import 'package:taung_thu_meit_swe/core/services/auth/session_provider.dart';
import 'package:taung_thu_meit_swe/core/services/backend/announcements_repository.dart';
import 'package:taung_thu_meit_swe/core/services/backend/public_api_models.dart';
import 'package:taung_thu_meit_swe/core/services/database/app_database.dart';
import 'package:taung_thu_meit_swe/core/services/database/database_providers.dart';
import 'package:taung_thu_meit_swe/core/services/database/drift_observation_repository.dart';
import 'package:taung_thu_meit_swe/core/services/disease/scan_history.dart';
import 'package:taung_thu_meit_swe/core/services/recovery/recovery_code_provider.dart';
import 'package:taung_thu_meit_swe/core/services/recovery/recovery_code_service.dart';
import 'package:taung_thu_meit_swe/core/services/sync/farmer_cloud_sync_service.dart';
import 'package:taung_thu_meit_swe/core/services/sync/sync_provider.dart';
import 'package:taung_thu_meit_swe/features/market/market_repository.dart';
import 'package:taung_thu_meit_swe/core/services/shops/shop_catalog.dart';
import 'package:taung_thu_meit_swe/core/services/shops/nearby_shops_service.dart';
import 'package:taung_thu_meit_swe/core/services/weather/weather_provider.dart';
import 'package:taung_thu_meit_swe/core/theme/theme_controller.dart';
import 'package:taung_thu_meit_swe/features/observations/observations_controller.dart';
import 'package:taung_thu_meit_swe/features/settings/settings_screen.dart';

class _TestUserIdNotifier extends CurrentUserIdNotifier {
  _TestUserIdNotifier(this._id);
  final String _id;

  @override
  String build() => _id;
}

class _NoopCloudSyncService implements FarmerCloudSyncService {
  final syncedProfiles = <String>[];

  @override
  Future<void> syncProfile(String userId) async {
    syncedProfiles.add(userId);
  }

  @override
  Future<int> syncNow(String userId) async => 0;

  @override
  Future<bool> restoreFromCloud(String userId) async => false;

  @override
  Future<int> pullObservations(String userId) async => 0;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  setUp(() {
    PackageInfo.setMockInitialValues(
      appName: 'Taung Thu Mate Swe',
      packageName: 'taung_thu_meit_swe',
      version: '1.0.0',
      buildNumber: '1',
      buildSignature: '',
    );
  });

  testWidgets('gear opens Settings with version and Records has no settings', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.binding.setSurfaceSize(const Size(360, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    SharedPreferences.setMockInitialValues({
      'app_locale_code': 'en',
      'farm_location_onboarding_done_v1': true,
      'farm_location_is_gps_v1': true,
      'farm_location_region_id_v1': 'bago',
      'farm_location_town_id_v1': 'taungoo',
      'farm_location_lat_v1': 18.942134,
      'farm_location_lng_v1': 96.4378,
    });
    final prefs = await SharedPreferences.getInstance();
    final db = AppDatabase(NativeDatabase.memory());
    final localRecovery = LocalRecoveryCodeService(
      readString: (key) async => prefs.getString(key),
      writeString: (key, value) => prefs.setString(key, value),
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          currentUserIdProvider.overrideWith(
            () => _TestUserIdNotifier('test-farmer-settings'),
          ),
          appDatabaseProvider.overrideWithValue(db),
          observationRepositoryProvider.overrideWithValue(
            DriftObservationRepository(db),
          ),
          farmerCloudBootstrapProvider.overrideWith((ref) async {}),
          recoveryCodeServiceProvider.overrideWithValue(localRecovery),
          farmerCloudSyncServiceProvider.overrideWithValue(
            _NoopCloudSyncService(),
          ),
          userObservationsStreamProvider.overrideWith((_) => Stream.value([])),
          localScansProvider.overrideWith((ref) async => const []),
          cloudScansProvider.overrideWith((ref) async => const []),
          listingsProvider.overrideWith((ref) async => const <models.Row>[]),
          shopCatalogProvider.overrideWith(
            (ref) async => const ShopCatalog(products: [], shops: []),
          ),
          nearbyShopsProvider.overrideWith(
            (ref) => const AsyncValue<List<NearbyShop>>.data([]),
          ),
          currentWeatherProvider.overrideWith(
            (ref) async => WeatherSnapshot(
              temperatureCelsius: 30,
              weatherCode: 0,
              fetchedAt: DateTime.utc(2026, 12, 24),
              rainChancePercent: 5,
            ),
          ),
          announcementsProvider.overrideWith(
            (ref) async => const <Announcement>[],
          ),
        ],
        child: const TaungThuMeitSweApp(),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    // Records tab no longer embeds the settings ExpansionTile.
    final quickRecords = find.byKey(const Key('quick_records_button'));
    await tester.ensureVisible(quickRecords);
    await tester.pumpAndSettle();
    await tester.tap(quickRecords);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text('Farm records'), findsOneWidget);
    expect(find.byType(ExpansionTile), findsNothing);
    expect(find.byKey(const Key('recovery_code_value')), findsNothing);
    // Records has no top bar or settings gear; settings lives on Home.
    expect(find.byKey(const Key('home_top_bar')), findsNothing);
    expect(find.byKey(const Key('settings_button')), findsNothing);

    final homeTab = find.descendant(
      of: find.byType(NavigationBar),
      matching: find.byIcon(Icons.home_outlined),
    );
    await tester.tap(homeTab);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.byKey(const Key('settings_button')), findsOneWidget);

    // Gear opens the dedicated Settings screen.
    await tester.tap(find.byKey(const Key('settings_button')));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.byKey(const Key('recovery_code_value')), findsOneWidget);
    expect(find.byKey(const Key('restore_code_input')), findsOneWidget);
    expect(find.byKey(const Key('restore_code_button')), findsOneWidget);
    expect(find.byKey(const Key('sync_now_button')), findsOneWidget);
    expect(find.byKey(const Key('change_location_button')), findsOneWidget);

    final settingsScroll = find
        .descendant(
          of: find.byType(SettingsScreen),
          matching: find.byType(Scrollable),
        )
        .first;
    await tester.scrollUntilVisible(
      find.byKey(const Key('settings_locale_toggle')),
      200,
      scrollable: settingsScroll,
    );
    expect(find.byKey(const Key('settings_locale_toggle')), findsOneWidget);

    // Appearance selector switches the live app to dark mode and persists it.
    await tester.scrollUntilVisible(
      find.byKey(const Key('theme_mode_dark')),
      200,
      scrollable: settingsScroll,
    );
    await tester.ensureVisible(find.byKey(const Key('theme_mode_dark')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('theme_mode_dark')));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(
      Theme.of(tester.element(find.byType(SettingsScreen))).brightness,
      Brightness.dark,
    );
    expect(prefs.getString(ThemeModeController.prefKey), 'dark');

    await tester.scrollUntilVisible(
      find.byKey(const Key('app_version_text')),
      200,
      scrollable: settingsScroll,
    );
    expect(find.byKey(const Key('app_version_text')), findsOneWidget);
    expect(find.text('Version 1.0.0 (1)'), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
    await db.close();
  });
}

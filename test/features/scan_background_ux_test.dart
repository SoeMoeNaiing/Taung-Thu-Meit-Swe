import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:taung_thu_meit_swe/app.dart';
import 'package:taung_thu_meit_swe/core/i18n/locale_controller.dart';
import 'package:taung_thu_meit_swe/core/models/weather_snapshot.dart';
import 'package:taung_thu_meit_swe/core/routing/app_router.dart';
import 'package:taung_thu_meit_swe/core/services/ai/disease_detector.dart';
import 'package:taung_thu_meit_swe/core/services/auth/auth_providers.dart';
import 'package:taung_thu_meit_swe/core/services/backend/announcements_repository.dart';
import 'package:taung_thu_meit_swe/core/services/backend/public_api_models.dart';
import 'package:taung_thu_meit_swe/core/services/disease/disease_data_service.dart';
import 'package:taung_thu_meit_swe/core/services/disease/knowledge_repository.dart';
import 'package:taung_thu_meit_swe/core/services/disease/scan_session_controller.dart';
import 'package:taung_thu_meit_swe/core/services/shops/nearby_shops_service.dart';
import 'package:taung_thu_meit_swe/core/services/shops/shop_catalog.dart';
import 'package:taung_thu_meit_swe/core/services/sync/pending_sync_provider.dart';
import 'package:taung_thu_meit_swe/core/services/sync/sync_provider.dart';
import 'package:taung_thu_meit_swe/core/services/weather/weather_provider.dart';
import 'package:taung_thu_meit_swe/core/theme/app_theme.dart';
import 'package:taung_thu_meit_swe/core/widgets/farm_ui_kit.dart';
import 'package:taung_thu_meit_swe/features/disease/disease_screen.dart';
import 'package:taung_thu_meit_swe/features/home/home_screen.dart';
import 'package:taung_thu_meit_swe/features/observations/observations_controller.dart';
import 'package:taung_thu_meit_swe/l10n/app_localizations.dart';

class _TestScanController extends ScanSessionController {
  _TestScanController(this._initial);
  final ScanSessionState _initial;

  @override
  ScanSessionState build() => _initial;

  void emit(ScanSessionState next) {
    state = next;
  }
}

class _FakeKnowledgeSync implements KnowledgeRepository {
  @override
  Future<KnowledgeSyncResult> syncIfNeeded({bool force = false}) async =>
      const KnowledgeSyncResult(
        version: 0,
        documentCount: 0,
        updated: false,
        offline: true,
      );

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

DiseaseDetection _detection({required bool healthy}) {
  return DiseaseDetection(
    plant: 'Rice',
    isHealthy: healthy,
    disease: healthy ? '' : 'Rice blast',
    confidence: 0.9,
    symptoms: healthy ? const [] : const ['Leaf spots'],
    treatment: healthy ? '' : 'Apply fungicide',
    prevention: 'Use resistant varieties',
    medications: const [],
    model: 'test-model',
    rawResponse: '',
    createdAt: DateTime.utc(2026, 12, 28),
  );
}

ScanSessionState _running({String imageName = 'leaf.jpg'}) {
  return ScanSessionState(
    generation: 1,
    status: ScanSessionStatus.analyzing,
    imageName: imageName,
    startedAt: DateTime.now(),
  );
}

ScanSessionState _completed({bool healthy = false}) {
  return ScanSessionState(
    generation: 1,
    status: ScanSessionStatus.completed,
    imageName: 'leaf.jpg',
    startedAt: DateTime.now().subtract(const Duration(seconds: 4)),
    result: _detection(healthy: healthy),
    savedToRecords: true,
  );
}

class _AppHarness {
  _AppHarness({required this.tester, required this.controller});
  final WidgetTester tester;
  final _TestScanController controller;

  ProviderContainer get container => ProviderScope.containerOf(
    tester.element(find.byType(TaungThuMeitSweApp)),
  );
}

Future<_AppHarness> _pumpApp(
  WidgetTester tester, {
  String locale = 'en',
  ScanSessionState initialState = ScanSessionState.idle,
}) async {
  const size = Size(360, 800);
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.binding.setSurfaceSize(size);
  addTearDown(() => tester.binding.setSurfaceSize(null));

  SharedPreferences.setMockInitialValues({
    'app_locale_code': locale,
    'appwrite_user_id': 'farmer-1',
    'farm_location_onboarding_done_v1': true,
    'farm_location_is_gps_v1': true,
    'farm_location_region_id_v1': 'bago',
    'farm_location_town_id_v1': 'taungoo',
    'farm_location_lat_v1': 18.942134,
    'farm_location_lng_v1': 96.4378,
  });
  final prefs = await SharedPreferences.getInstance();
  final controller = _TestScanController(initialState);

  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        farmerIdentityBootstrapProvider.overrideWith((ref) async => 'farmer-1'),
        farmerCloudBootstrapProvider.overrideWith((ref) async {}),
        extraPendingSyncCountProvider.overrideWith((ref) async => 0),
        userObservationsStreamProvider.overrideWith(
          (_) => Stream.value(const []),
        ),
        shopCatalogProvider.overrideWith(
          (ref) async => const ShopCatalog(products: [], shops: []),
        ),
        nearbyShopsProvider.overrideWith(
          (ref) => const AsyncValue<List<NearbyShop>>.data([]),
        ),
        currentWeatherProvider.overrideWith(
          (ref) async => WeatherSnapshot(
            temperatureCelsius: 30,
            weatherCode: 1,
            fetchedAt: DateTime.utc(2026, 12, 28),
            rainChancePercent: 20,
          ),
        ),
        announcementsProvider.overrideWith(
          (ref) async => const <Announcement>[],
        ),
        knowledgeRepositoryProvider.overrideWithValue(_FakeKnowledgeSync()),
        scanSessionControllerProvider.overrideWith(() => controller),
      ],
      child: const TaungThuMeitSweApp(),
    ),
  );
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 100));
  expect(find.byType(HomeScreen), findsOneWidget);
  return _AppHarness(tester: tester, controller: controller);
}

Future<void> _tapAndSettleRoute(
  WidgetTester tester,
  Finder target, {
  bool tickerActive = false,
}) async {
  await tester.tap(target);
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 400));
  if (!tickerActive) await tester.pump();
}

Finder _snackbarAction(String label) {
  return find.descendant(
    of: find.byKey(const Key('scan_completion_snackbar')),
    matching: find.text(label),
  );
}

void main() {
  testWidgets('Home active scan banner opens Disease and keeps session alive', (
    tester,
  ) async {
    final app = await _pumpApp(tester, initialState: _running());

    expect(find.byKey(const Key('home_active_scan_banner')), findsOneWidget);
    expect(find.byKey(const Key('home_scan_progress_stage')), findsOneWidget);
    expect(
      tester
          .widget<Text>(find.byKey(const Key('home_scan_progress_stage')))
          .data,
      'Thinking about your photo…',
    );
    expect(find.byKey(const Key('home_scan_progress_elapsed')), findsOneWidget);
    expect(
      find.byKey(const Key('home_scan_progress_view_button')),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);

    await _tapAndSettleRoute(
      tester,
      find.byKey(const Key('home_scan_progress_view_button')),
      tickerActive: true,
    );
    expect(find.byType(DiseaseScreen), findsOneWidget);
    expect(find.byKey(const Key('disease_scan_progress_card')), findsOneWidget);
    expect(
      find.byKey(const Key('disease_scan_progress_stage')),
      findsOneWidget,
    );
    // Home stays mounted underneath with its own scoped progress keys.
    expect(
      find.byKey(const Key('home_active_scan_banner'), skipOffstage: false),
      findsOneWidget,
    );
    expect(
      find.byKey(const Key('home_scan_progress_stage'), skipOffstage: false),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);

    // Completing while viewing Disease updates the screen without a SnackBar.
    app.controller.emit(_completed());
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byKey(const Key('scan_completion_snackbar')), findsNothing);
    expect(find.byKey(const Key('disease_scan_progress_card')), findsNothing);
    expect(find.byType(DiseaseResultCard), findsOneWidget);

    await _tapAndSettleRoute(tester, find.byType(FarmBackButton));
    expect(find.byType(HomeScreen), findsOneWidget);
    expect(find.byKey(const Key('home_active_scan_banner')), findsNothing);
    expect(find.byKey(const Key('scan_completion_snackbar')), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('completion on Home shows a SnackBar and View opens Disease', (
    tester,
  ) async {
    final app = await _pumpApp(tester);

    app.controller.emit(_running());
    await tester.pump();
    expect(find.byKey(const Key('home_active_scan_banner')), findsOneWidget);

    app.controller.emit(_completed());
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    final snack = find.byKey(const Key('scan_completion_snackbar'));
    expect(snack, findsOneWidget);
    expect(
      find.descendant(
        of: snack,
        matching: find.textContaining('Crop check complete — Rice blast'),
      ),
      findsOneWidget,
    );
    final action = _snackbarAction('View');
    expect(action, findsOneWidget);
    expect(find.byKey(const Key('home_active_scan_banner')), findsNothing);

    await _tapAndSettleRoute(tester, action);
    expect(find.byType(DiseaseScreen), findsOneWidget);
    expect(find.textContaining('Rice blast'), findsWidgets);
    expect(find.byKey(const Key('disease_scan_progress_card')), findsNothing);
    expect(find.byType(DiseaseResultCard), findsOneWidget);
    expect(tester.takeException(), isNull);

    // Let the SnackBar auto-dismiss timer finish so no timer is left pending.
    await tester.pump(const Duration(seconds: 7));
    await tester.pump();
  });

  testWidgets('failed scan notification opens Disease with retry message', (
    tester,
  ) async {
    final app = await _pumpApp(tester);

    app.controller.emit(_running());
    await tester.pump();
    app.controller.emit(
      ScanSessionState(
        generation: 1,
        status: ScanSessionStatus.failed,
        imageName: 'leaf.jpg',
        startedAt: DateTime.now(),
        failureCode: 'busy',
        failureHttpStatus: 503,
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    final snack = find.byKey(const Key('scan_completion_snackbar'));
    expect(snack, findsOneWidget);
    expect(
      find.descendant(
        of: snack,
        matching: find.textContaining('Crop check could not finish'),
      ),
      findsOneWidget,
    );
    expect(find.byKey(const Key('home_active_scan_banner')), findsNothing);

    await _tapAndSettleRoute(tester, _snackbarAction('View'));
    expect(find.byType(DiseaseScreen), findsOneWidget);
    expect(
      find.text(
        'Crop check is busy right now. Wait a moment and try this photo again.',
      ),
      findsOneWidget,
    );
    expect(find.text('Try again'), findsOneWidget);
    expect(find.byKey(const Key('disease_scan_progress_card')), findsNothing);
    expect(tester.takeException(), isNull);

    await tester.pump(const Duration(seconds: 7));
    await tester.pump();
  });

  testWidgets(
    'completion while app is backgrounded defers SnackBar until resume',
    (tester) async {
      void resumeApp() {
        tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.inactive,
        );
        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.resumed,
        );
      }

      addTearDown(() {
        final state = tester.binding.lifecycleState;
        if (state == null || state == AppLifecycleState.resumed) return;
        if (state == AppLifecycleState.paused) {
          tester.binding.handleAppLifecycleStateChanged(
            AppLifecycleState.hidden,
          );
        }
        if (state == AppLifecycleState.paused ||
            state == AppLifecycleState.hidden) {
          tester.binding.handleAppLifecycleStateChanged(
            AppLifecycleState.inactive,
          );
        }
        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.resumed,
        );
      });
      final app = await _pumpApp(tester);

      app.controller.emit(_running());
      await tester.pump();
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);

      app.controller.emit(_completed(healthy: true));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.byKey(const Key('scan_completion_snackbar')), findsNothing);

      resumeApp();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      final snack = find.byKey(const Key('scan_completion_snackbar'));
      expect(snack, findsOneWidget);
      expect(
        find.descendant(
          of: snack,
          matching: find.textContaining('Crop check complete — healthy plant'),
        ),
        findsOneWidget,
      );
      expect(_snackbarAction('View'), findsOneWidget);
      expect(tester.takeException(), isNull);

      await tester.pump(const Duration(seconds: 7));
      await tester.pump();
    },
  );

  testWidgets(
    'leaving Disease while running shows Home banner and completion notice',
    (tester) async {
      final app = await _pumpApp(tester);
      app.container.read(appRouterProvider).pushNamed('disease');
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.byType(DiseaseScreen), findsOneWidget);
      expect(find.byKey(const Key('disease_scan_progress_card')), findsNothing);

      app.controller.emit(_running());
      await tester.pump();
      expect(
        find.byKey(const Key('disease_scan_progress_card')),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);

      await _tapAndSettleRoute(
        tester,
        find.byType(FarmBackButton),
        tickerActive: true,
      );
      expect(find.byType(DiseaseScreen), findsNothing);
      expect(find.byType(HomeScreen), findsOneWidget);
      expect(find.byKey(const Key('home_active_scan_banner')), findsOneWidget);

      app.controller.emit(_completed());
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      final snack = find.byKey(const Key('scan_completion_snackbar'));
      expect(snack, findsOneWidget);
      expect(
        find.descendant(
          of: snack,
          matching: find.textContaining('Crop check complete — Rice blast'),
        ),
        findsOneWidget,
      );
      expect(find.byKey(const Key('home_active_scan_banner')), findsNothing);
      expect(tester.takeException(), isNull);

      await _tapAndSettleRoute(tester, _snackbarAction('View'));
      expect(find.byType(DiseaseScreen), findsOneWidget);
      expect(find.byType(DiseaseResultCard), findsOneWidget);
      expect(tester.takeException(), isNull);

      await tester.pump(const Duration(seconds: 7));
      await tester.pump();
    },
  );
}

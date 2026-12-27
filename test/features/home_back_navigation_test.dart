import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:taung_thu_meit_swe/core/i18n/locale_controller.dart';
import 'package:taung_thu_meit_swe/core/models/weather_snapshot.dart';
import 'package:taung_thu_meit_swe/core/services/backend/announcements_repository.dart';
import 'package:taung_thu_meit_swe/core/services/backend/public_api_models.dart';
import 'package:taung_thu_meit_swe/core/services/shops/nearby_shops_service.dart';
import 'package:taung_thu_meit_swe/core/services/shops/shop_catalog.dart';
import 'package:taung_thu_meit_swe/core/services/weather/weather_provider.dart';
import 'package:taung_thu_meit_swe/core/theme/app_theme.dart';
import 'package:taung_thu_meit_swe/features/home/home_screen.dart';
import 'package:taung_thu_meit_swe/features/observations/observations_controller.dart';
import 'package:taung_thu_meit_swe/l10n/app_localizations.dart';

Future<void> _pumpHome(WidgetTester tester) async {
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
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        userObservationsStreamProvider.overrideWith((_) => Stream.value([])),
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
            fetchedAt: DateTime.utc(2026, 12, 27),
            rainChancePercent: 20,
          ),
        ),
        announcementsProvider.overrideWith(
          (ref) async => const <Announcement>[],
        ),
      ],
      child: MaterialApp(
        theme: AppTheme.light(languageCode: 'en'),
        locale: const Locale('en'),
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        home: const HomeScreen(),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Finder _navIcon(IconData icon) => find.descendant(
  of: find.byType(NavigationBar),
  matching: find.byIcon(icon),
);

void main() {
  testWidgets('Android back walks tab history before showing exit hint', (
    tester,
  ) async {
    await _pumpHome(tester);
    expect(tester.takeException(), isNull);

    // Home -> Shops -> Market.
    await tester.ensureVisible(
      find.byKey(const Key('quick_buy_inputs_button')),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('quick_buy_inputs_button')));
    await tester.pumpAndSettle();
    expect(find.text('Farm shops & products'), findsOneWidget);

    await tester.tap(_navIcon(Icons.shopping_basket_outlined));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 320));
    expect(find.byKey(const Key('home_disease_hero')), findsNothing);

    // First back returns to Shops, not straight to Home.
    await tester.binding.handlePopRoute();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 320));
    expect(find.text('Farm shops & products'), findsOneWidget);

    // Second back returns to Home.
    await tester.binding.handlePopRoute();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 320));
    // Home kept its scroll position; scroll back up to the hero.
    await tester.drag(find.byType(ListView).first, const Offset(0, 1200));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('home_disease_hero')), findsOneWidget);

    // Back on Home does not exit immediately; it shows the exit hint.
    await tester.binding.handlePopRoute();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));
    expect(find.byKey(const Key('home_exit_hint')), findsOneWidget);
    expect(find.byKey(const Key('home_disease_hero')), findsOneWidget);
    await tester.pump(const Duration(seconds: 3));
  });

  testWidgets('Home renders layered glass cards in dark mode at 360px', (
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
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          userObservationsStreamProvider.overrideWith((_) => Stream.value([])),
          shopCatalogProvider.overrideWith(
            (ref) async => const ShopCatalog(products: [], shops: []),
          ),
          nearbyShopsProvider.overrideWith(
            (ref) => const AsyncValue<List<NearbyShop>>.data([]),
          ),
          currentWeatherProvider.overrideWith(
            (ref) async => WeatherSnapshot(
              temperatureCelsius: 27,
              weatherCode: 2,
              fetchedAt: DateTime.utc(2026, 12, 27),
              rainChancePercent: 30,
            ),
          ),
          announcementsProvider.overrideWith(
            (ref) async => const <Announcement>[],
          ),
        ],
        child: MaterialApp(
          theme: AppTheme.dark(languageCode: 'en'),
          locale: const Locale('en'),
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          home: const HomeScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.byKey(const Key('home_disease_hero')), findsOneWidget);
    expect(find.byKey(const Key('home_today_card')), findsOneWidget);
    final scaffold = tester.widget<Scaffold>(find.byType(Scaffold).first);
    final context = tester.element(find.byKey(const Key('home_today_card')));
    expect(Theme.of(context).brightness, Brightness.dark);
    expect(scaffold.backgroundColor, isNull);
  });
}

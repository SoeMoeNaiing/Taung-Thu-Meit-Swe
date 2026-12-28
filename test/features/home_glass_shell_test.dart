import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:taung_thu_meit_swe/core/i18n/locale_controller.dart';
import 'package:taung_thu_meit_swe/core/models/weather_snapshot.dart';
import 'package:taung_thu_meit_swe/core/services/backend/announcements_repository.dart';
import 'package:taung_thu_meit_swe/core/services/backend/public_api_models.dart';
import 'package:taung_thu_meit_swe/core/services/disease/disease_data_service.dart';
import 'package:taung_thu_meit_swe/core/services/shops/shop_catalog.dart';
import 'package:taung_thu_meit_swe/core/services/weather/weather_provider.dart';
import 'package:taung_thu_meit_swe/core/theme/app_theme.dart';
import 'package:taung_thu_meit_swe/core/widgets/farm_ui_kit.dart';
import 'package:taung_thu_meit_swe/features/home/home_screen.dart';
import 'package:taung_thu_meit_swe/features/observations/observations_controller.dart';
import 'package:taung_thu_meit_swe/l10n/app_localizations.dart';

ShopCatalog _catalog() {
  return ShopCatalog(
    products: [
      Product(
        id: 'p1',
        name: 'Fungicide Plus',
        category: 'မှိုသတ်ဆေး',
        price: 12000,
        stock: 4,
        unit: 'bottle',
        shopId: 's-taungoo',
      ),
      Product(
        id: 'p2',
        name: 'Urea Fertilizer',
        category: 'ဓာတ်မြေဩဇာ',
        price: 25000,
        stock: 6,
        unit: 'bag',
        shopId: 's-mandalaya',
      ),
    ],
    shops: [
      Shop(
        id: 's-taungoo',
        name: 'Taungoo Agro',
        township: 'Taungoo Township',
        lat: 18.9435,
        lng: 96.4340,
        status: 'verified',
      ),
      Shop(
        id: 's-mandalaya',
        name: 'Mandalay Agro',
        township: 'Mandalay',
        lat: 21.9588,
        lng: 96.0891,
        status: 'verified',
      ),
    ],
  );
}

final _hotWeather = WeatherSnapshot(
  temperatureCelsius: 35,
  weatherCode: 0,
  fetchedAt: DateTime.utc(2026, 12, 23),
  rainChancePercent: 10,
);

Future<void> _pumpShell(
  WidgetTester tester, {
  String locale = 'en',
  Brightness brightness = Brightness.light,
  Size size = const Size(360, 800),
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.binding.setSurfaceSize(size);
  addTearDown(() => tester.binding.setSurfaceSize(null));
  SharedPreferences.setMockInitialValues({
    'app_locale_code': locale,
    'farm_location_onboarding_done_v1': true,
    'farm_location_is_gps_v1': true,
    'farm_location_region_id_v1': 'bago',
    'farm_location_town_id_v1': 'taungoo',
    'farm_location_lat_v1': 18.942134,
    'farm_location_lng_v1': 96.4378,
  });
  final prefs = await SharedPreferences.getInstance();
  final catalog = _catalog();
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        userObservationsStreamProvider.overrideWith((_) => Stream.value([])),
        shopCatalogProvider.overrideWith((ref) async => catalog),
        currentWeatherProvider.overrideWith((ref) async => _hotWeather),
        announcementsProvider.overrideWith(
          (ref) async => const <Announcement>[],
        ),
      ],
      child: MaterialApp(
        theme: brightness == Brightness.dark
            ? AppTheme.dark(languageCode: locale)
            : AppTheme.light(languageCode: locale),
        locale: Locale(locale),
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        home: const HomeScreen(),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _safeTap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

Finder _shopsScrollable() {
  return find
      .descendant(
        of: find.byType(CustomScrollView),
        matching: find.byType(Scrollable),
      )
      .first;
}

void main() {
  for (final locale in ['en', 'my']) {
    testWidgets('Home title clears language and settings controls ($locale)', (
      tester,
    ) async {
      await _pumpShell(tester, locale: locale);
      expect(tester.takeException(), isNull);

      final title = find.byKey(const Key('home_app_title'));
      final logo = find.byKey(const Key('home_brand_logo'));
      final medallion = find.byKey(const Key('home_brand_medallion'));
      final toggle = find.byKey(const Key('locale_toggle_button'));
      final settings = find.byKey(const Key('settings_button'));
      final topBar = find.byKey(const Key('home_top_bar'));
      expect(title, findsOneWidget);
      expect(logo, findsOneWidget);
      expect(medallion, findsOneWidget);
      expect(toggle, findsOneWidget);
      expect(settings, findsOneWidget);
      expect(topBar, findsOneWidget);
      expect(find.text('Taung Thu Mate Swe'), findsOneWidget);
      expect(tester.widget(topBar), isA<FarmGlassSurface>());

      final logoImage = tester.widget<Image>(logo);
      expect(logoImage.image, isA<AssetImage>());
      expect((logoImage.image as AssetImage).assetName, 'assets/farmer.png');
      final barRect = tester.getRect(topBar);
      final logoRect = tester.getRect(logo);
      final titleRect = tester.getRect(title);
      final toggleRect = tester.getRect(toggle);
      final settingsRect = tester.getRect(settings);
      expect(logoRect.width, greaterThan(20));
      expect(logoRect.height, greaterThan(20));
      expect(logoRect.left, greaterThanOrEqualTo(barRect.left));
      expect(logoRect.right, lessThanOrEqualTo(titleRect.left));
      expect(titleRect.left, greaterThanOrEqualTo(barRect.left));
      expect(titleRect.right, lessThanOrEqualTo(toggleRect.left));
      expect(toggleRect.right, lessThanOrEqualTo(settingsRect.left));
      expect(settingsRect.right, lessThanOrEqualTo(barRect.right));
      expect(toggleRect.height, greaterThanOrEqualTo(44));
      expect(settingsRect.height, greaterThanOrEqualTo(44));

      final heroRect = tester.getRect(
        find.byKey(const Key('home_disease_hero')),
      );
      expect(heroRect.top, greaterThanOrEqualTo(barRect.bottom));

      expect(
        tester.widget(find.byKey(const Key('home_today_card'))),
        isA<FarmGlassSurface>(),
      );
      for (final key in [
        'quick_buy_inputs_button',
        'quick_sell_produce_button',
        'quick_records_button',
      ]) {
        expect(tester.widget(find.byKey(Key(key))), isA<FarmGlassSurface>());
      }
    });
  }

  testWidgets(
    'Home top bar hides on scroll down and returns on scroll up/tab',
    (tester) async {
      await _pumpShell(tester);
      expect(tester.takeException(), isNull);

      final topBar = find.byKey(const Key('home_top_bar'));
      double topBarTop() => tester.getTopLeft(topBar).dy;
      expect(topBarTop(), greaterThanOrEqualTo(0));

      final scrollable = find.byType(ListView).first;
      await tester.drag(scrollable, const Offset(0, -20));
      await tester.pumpAndSettle();
      expect(topBarTop(), greaterThanOrEqualTo(0));

      await tester.drag(scrollable, const Offset(0, -360));
      await tester.pumpAndSettle();
      expect(topBarTop(), lessThan(0));

      await tester.drag(scrollable, const Offset(0, 160));
      await tester.pumpAndSettle();
      expect(topBarTop(), greaterThanOrEqualTo(0));

      await tester.drag(scrollable, const Offset(0, -360));
      await tester.pumpAndSettle();
      expect(topBarTop(), lessThan(0));

      final shopsIcon = find.descendant(
        of: find.byType(NavigationBar),
        matching: find.byIcon(Icons.storefront_outlined),
      );
      await tester.tap(shopsIcon);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.byKey(const Key('shops_header_card')), findsOneWidget);
      expect(topBarTop(), greaterThanOrEqualTo(0));
    },
  );

  testWidgets('Bottom navigation sits in a glass dock', (tester) async {
    await _pumpShell(tester);
    expect(tester.takeException(), isNull);

    final dock = find.byKey(const Key('farm_bottom_nav'));
    expect(dock, findsOneWidget);
    expect(tester.widget(dock), isA<FarmGlassSurface>());
    expect(
      find.descendant(of: dock, matching: find.byType(NavigationBar)),
      findsOneWidget,
    );
    final nav = tester.widget<NavigationBar>(find.byType(NavigationBar));
    expect(nav.height, 68);
    expect(nav.backgroundColor, Colors.transparent);
    expect(find.byType(NavigationRail), findsNothing);
  });

  testWidgets('Desktop shell wraps NavigationRail in glass', (tester) async {
    await _pumpShell(tester, size: const Size(900, 800));
    expect(tester.takeException(), isNull);

    final rail = find.byType(NavigationRail);
    expect(rail, findsOneWidget);
    expect(find.byType(NavigationBar), findsNothing);
    final railPanel = find.byKey(const Key('farm_rail_nav'));
    expect(railPanel, findsOneWidget);
    expect(tester.widget(railPanel), isA<FarmGlassSurface>());
    expect(find.descendant(of: railPanel, matching: rail), findsOneWidget);
    expect(find.byKey(const Key('home_top_bar')), findsOneWidget);
  });

  for (final brightness in Brightness.values) {
    for (final locale in ['en', 'my']) {
      testWidgets('Shops uses glass header/weather and solid cards '
          '(${brightness.name}, $locale)', (tester) async {
        await _pumpShell(tester, locale: locale, brightness: brightness);
        expect(tester.takeException(), isNull);

        await _safeTap(
          tester,
          find.byKey(const Key('quick_buy_inputs_button')),
        );
        expect(tester.takeException(), isNull);

        final header = find.byKey(const Key('shops_header_card'));
        final weather = find.byKey(const Key('shops_weather_tip'));
        expect(header, findsOneWidget);
        expect(weather, findsOneWidget);
        expect(tester.widget(header), isA<FarmGlassSurface>());
        expect(tester.widget(weather), isA<FarmGlassSurface>());
        expect(tester.widget<FarmGlassSurface>(weather).blur, 14);
        expect(find.text('Today’s farm tip'), findsNothing);
        expect(find.text("Today's farm tip"), findsNothing);
        expect(find.text('ယနေ့ လယ်ယာအကြံဉာဏ်'), findsNothing);
        expect(find.byKey(const Key('nearby_shops_strip')), findsNothing);

        final productCard = find.byKey(const Key('product_card_p1'));
        await tester.scrollUntilVisible(
          productCard,
          240,
          scrollable: _shopsScrollable(),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(tester.widget(productCard), isA<FarmCard>());
        expect(
          find.descendant(
            of: productCard,
            matching: find.byType(FarmGlassSurface),
          ),
          findsNothing,
        );
      });
    }
  }
}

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
        shopId: 's-mandalay',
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
        id: 's-mandalay',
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

Future<SharedPreferences> _pumpHome(
  WidgetTester tester, {
  required String localeCode,
  bool weatherFails = false,
}) async {
  await tester.binding.setSurfaceSize(const Size(360, 800));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  SharedPreferences.setMockInitialValues({
    'app_locale_code': localeCode,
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
        currentWeatherProvider.overrideWith(
          (ref) async =>
              weatherFails ? throw StateError('weather offline') : _hotWeather,
        ),
        announcementsProvider.overrideWith(
          (ref) async => const <Announcement>[],
        ),
      ],
      child: MaterialApp(
        theme: AppTheme.light(languageCode: localeCode),
        locale: Locale(localeCode),
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        home: const HomeScreen(),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return prefs;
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

Future<void> _scrollShopsTo(
  WidgetTester tester,
  Finder finder, {
  double delta = 240,
}) async {
  await tester.scrollUntilVisible(
    finder,
    delta,
    scrollable: _shopsScrollable(),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('Home Today card and Shops filters work at 360px', (
    tester,
  ) async {
    await _pumpHome(tester, localeCode: 'en');
    expect(tester.takeException(), isNull);

    // Disease scan is a highlighted hero card above the Today card.
    final heroFinder = find.byKey(const Key('home_disease_hero'));
    final todayFinder = find.byKey(const Key('home_today_card'));
    expect(heroFinder, findsOneWidget);
    expect(todayFinder, findsOneWidget);
    expect(
      find.descendant(
        of: heroFinder,
        matching: find.byKey(const Key('disease_scan_button')),
      ),
      findsOneWidget,
    );
    expect(
      tester.getTopLeft(heroFinder).dy,
      lessThan(tester.getTopLeft(todayFinder).dy),
    );
    expect(find.text('Check crop disease'), findsOneWidget);
    expect(find.text('Scan a leaf'), findsOneWidget);

    // Today card: resolved GPS place, weather, actionable tips and shops.
    expect(find.byKey(const Key('active_location_label')), findsOneWidget);
    expect(find.text('Near Taungoo • Bago Region'), findsOneWidget);
    expect(
      find.byKey(const Key('weather_change_location_link')),
      findsOneWidget,
    );
    expect(find.text('35.0 °C'), findsOneWidget);
    expect(find.text('What to do now'), findsOneWidget);
    expect(find.byKey(const Key('weather_tips_heading')), findsOneWidget);
    expect(find.textContaining('Clear and dry'), findsOneWidget);
    expect(find.textContaining('Very hot'), findsOneWidget);
    expect(find.byKey(const Key('nearby_shops_strip')), findsOneWidget);
    expect(find.text('Shops near Taungoo'), findsOneWidget);
    expect(find.byKey(const Key('nearby_shop_s-taungoo')), findsOneWidget);

    for (final key in [
      'quick_buy_inputs_button',
      'quick_sell_produce_button',
      'quick_records_button',
    ]) {
      expect(find.byKey(Key(key)), findsOneWidget, reason: key);
    }

    // Voice card sits below the Today card and is still reachable.
    await tester.scrollUntilVisible(
      find.byKey(const Key('voice_talker_button')),
      240,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.byKey(const Key('voice_talker_button')), findsOneWidget);
    await tester.scrollUntilVisible(
      find.byKey(const Key('quick_buy_inputs_button')),
      -240,
      scrollable: find.byType(Scrollable).first,
    );

    // Local shop is ranked first, far Mandalay shop comes after it.
    final localFinder = find.byKey(const Key('nearby_shop_s-taungoo'));
    final farFinder = find.byKey(const Key('nearby_shop_s-mandalay'));
    if (farFinder.evaluate().isNotEmpty) {
      expect(
        tester.getTopLeft(farFinder).dx,
        greaterThan(tester.getTopLeft(localFinder).dx),
      );
    }

    // Quick action opens the Shops tab.
    await _safeTap(tester, find.byKey(const Key('quick_buy_inputs_button')));
    expect(tester.takeException(), isNull);
    expect(find.text('Farm shop'), findsOneWidget);
    expect(find.byKey(const Key('open_orders_button')), findsOneWidget);
    expect(find.byKey(const Key('shops_weather_tip')), findsNothing);
    expect(find.textContaining('Very hot — stock up on water'), findsNothing);
    expect(find.byKey(const Key('shops_mode_products')), findsOneWidget);
    expect(find.byKey(const Key('shops_mode_shops')), findsOneWidget);
    expect(find.byKey(const Key('shops_search_button')), findsOneWidget);
    expect(find.byKey(const Key('shops_filters_button')), findsOneWidget);
    expect(find.byKey(const Key('nearby_shops_strip')), findsNothing);
    expect(find.byKey(const Key('shops_app_bar')), findsOneWidget);
    expect(find.byKey(const Key('shops_header_card')), findsNothing);
    expect(find.byKey(const Key('shops_catalog_header')), findsOneWidget);
    expect(
      tester.getSize(find.byKey(const Key('shops_app_bar'))).height,
      lessThan(80),
    );

    // Single-column product cards sit below the pocket Shops command bar.
    await _scrollShopsTo(tester, find.byKey(const Key('product_card_p1')));
    expect(find.text('Fungicide Plus'), findsOneWidget);
    expect(find.byKey(const Key('buy_product_p1')), findsOneWidget);
    await _scrollShopsTo(tester, find.byKey(const Key('product_card_p2')));
    expect(find.text('Urea Fertilizer'), findsOneWidget);
    expect(find.byKey(const Key('buy_product_p2')), findsOneWidget);

    // Filters sheet: apply in-stock + category, then clear.
    await _safeTap(tester, find.byKey(const Key('shops_filters_button')));
    expect(tester.takeException(), isNull);
    expect(
      find.descendant(
        of: find.byKey(const Key('shops_filters_sheet')),
        matching: find.text('Filter & sort'),
      ),
      findsOneWidget,
    );
    expect(find.byKey(const Key('filter_in_stock_chip')), findsOneWidget);
    expect(find.byKey(const Key('reset_filters_button')), findsOneWidget);

    await _safeTap(tester, find.byKey(const Key('filter_in_stock_chip')));
    await _safeTap(tester, find.widgetWithText(ChoiceChip, 'မှိုသတ်ဆေး'));
    await _safeTap(tester, find.byKey(const Key('apply_filters_button')));
    expect(tester.takeException(), isNull);

    final badge = find.byKey(const Key('shops_filter_badge'));
    expect(badge, findsOneWidget);
    expect(
      find.descendant(of: badge, matching: find.text('2')),
      findsOneWidget,
    );
    expect(find.widgetWithText(InputChip, 'In stock'), findsOneWidget);
    expect(find.widgetWithText(InputChip, 'မှိုသတ်ဆေး'), findsOneWidget);
    expect(find.byKey(const Key('clear_filters_button')), findsOneWidget);
    await _scrollShopsTo(tester, find.byKey(const Key('product_card_p1')));
    expect(find.text('Fungicide Plus'), findsOneWidget);
    expect(find.text('Urea Fertilizer'), findsNothing);

    await _safeTap(tester, find.byKey(const Key('clear_filters_button')));
    expect(tester.takeException(), isNull);
    expect(find.byKey(const Key('shops_filter_badge')), findsNothing);
    expect(find.byKey(const Key('clear_filters_button')), findsNothing);
    expect(find.byKey(const Key('shops_filters_button')), findsOneWidget);
    await _scrollShopsTo(tester, find.byKey(const Key('product_card_p1')));
    expect(find.text('Fungicide Plus'), findsOneWidget);
    await _scrollShopsTo(tester, find.byKey(const Key('product_card_p2')));
    expect(find.text('Urea Fertilizer'), findsOneWidget);
  });

  testWidgets('Shops tab switches mode and filters by area', (tester) async {
    await _pumpHome(tester, localeCode: 'en');
    await _safeTap(tester, find.byKey(const Key('quick_buy_inputs_button')));
    expect(tester.takeException(), isNull);

    await _safeTap(tester, find.byKey(const Key('shops_mode_shops')));
    expect(tester.takeException(), isNull);
    expect(find.text('2 shops'), findsOneWidget);
    expect(find.byKey(const Key('shop_card_s-taungoo')), findsOneWidget);
    expect(find.byKey(const Key('view_products_s-taungoo')), findsOneWidget);

    await _safeTap(tester, find.byKey(const Key('shops_filters_button')));
    expect(find.text('Town'), findsOneWidget);
    await _safeTap(tester, find.widgetWithText(ChoiceChip, 'Mandalay'));
    await _safeTap(tester, find.byKey(const Key('apply_filters_button')));
    expect(tester.takeException(), isNull);

    final shopBadge = find.byKey(const Key('shops_filter_badge'));
    expect(shopBadge, findsOneWidget);
    expect(
      find.descendant(of: shopBadge, matching: find.text('1')),
      findsOneWidget,
    );
    expect(find.widgetWithText(InputChip, 'Mandalay'), findsOneWidget);
    expect(find.text('1 shop'), findsOneWidget);
    expect(find.byKey(const Key('view_products_s-mandalay')), findsOneWidget);

    await _safeTap(tester, find.byKey(const Key('clear_filters_button')));
    expect(tester.takeException(), isNull);
    expect(find.byKey(const Key('shops_filter_badge')), findsNothing);
    expect(find.byKey(const Key('clear_filters_button')), findsNothing);
    expect(find.byKey(const Key('shops_filters_button')), findsOneWidget);
    expect(find.text('2 shops'), findsOneWidget);
  });

  testWidgets('Home shows a neutral farm tip when weather is unavailable', (
    tester,
  ) async {
    await _pumpHome(tester, localeCode: 'en', weatherFails: true);
    expect(tester.takeException(), isNull);
    expect(find.byKey(const Key('weather_neutral_tip')), findsOneWidget);
    expect(find.byKey(const Key('weather_tips_heading')), findsOneWidget);
    expect(
      find.textContaining('Check your crops and ask a nearby shop'),
      findsOneWidget,
    );
    expect(find.byKey(const Key('home_today_card')), findsOneWidget);
  });

  testWidgets('Burmese Home and Shops layouts fit 360px without overflow', (
    tester,
  ) async {
    await _pumpHome(tester, localeCode: 'my');
    expect(tester.takeException(), isNull);

    expect(find.byKey(const Key('home_disease_hero')), findsOneWidget);
    expect(find.text('အရွက်ရောဂါ စစ်ဆေးရန်'), findsOneWidget);
    expect(find.text('အရွက်စစ်ဆေးမည်'), findsOneWidget);
    expect(find.text('ယခု လုပ်ဆောင်ရန်'), findsOneWidget);
    expect(find.text('တောင်ငူ အနီး • ပဲခူးတိုင်းဒေသကြီး'), findsOneWidget);
    expect(find.text('တောင်ငူ အနီး ဆိုင်များ'), findsOneWidget);
    expect(find.byKey(const Key('nearby_shop_s-taungoo')), findsOneWidget);
    expect(find.byKey(const Key('quick_buy_inputs_button')), findsOneWidget);

    await _safeTap(tester, find.byKey(const Key('quick_buy_inputs_button')));
    expect(tester.takeException(), isNull);
    expect(find.text('လယ်ယာဆိုင်'), findsOneWidget);
    expect(find.byKey(const Key('open_orders_button')), findsOneWidget);
    expect(find.byKey(const Key('shops_app_bar')), findsOneWidget);
    expect(find.byKey(const Key('shops_weather_tip')), findsNothing);
    expect(find.byKey(const Key('shops_filters_button')), findsOneWidget);

    await _safeTap(tester, find.byKey(const Key('shops_filters_button')));
    expect(tester.takeException(), isNull);
    expect(find.text('စစ်ထုတ်ခြင်းနှင့် စီစဉ်ခြင်း'), findsOneWidget);

    await _safeTap(tester, find.byKey(const Key('filter_in_stock_chip')));
    await _safeTap(tester, find.byKey(const Key('apply_filters_button')));
    expect(tester.takeException(), isNull);
    final myBadge = find.byKey(const Key('shops_filter_badge'));
    expect(myBadge, findsOneWidget);
    expect(
      find.descendant(of: myBadge, matching: find.text('1')),
      findsOneWidget,
    );
    expect(find.widgetWithText(InputChip, 'လက်ကျန်ရှိ'), findsOneWidget);

    await _safeTap(tester, find.byKey(const Key('clear_filters_button')));
    expect(tester.takeException(), isNull);
    expect(find.byKey(const Key('shops_filter_badge')), findsNothing);
    expect(find.byKey(const Key('shops_filters_button')), findsOneWidget);
  });
}

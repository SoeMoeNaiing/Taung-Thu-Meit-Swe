import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:taung_thu_meit_swe/core/i18n/locale_controller.dart';
import 'package:taung_thu_meit_swe/core/models/weather_snapshot.dart';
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
        currentWeatherProvider.overrideWith((ref) async => _hotWeather),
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

void main() {
  testWidgets('Home Today card and Shops filters work at 360px', (
    tester,
  ) async {
    await _pumpHome(tester, localeCode: 'en');
    expect(tester.takeException(), isNull);

    // Compact Today card: resolved GPS place, weather, tips and nearby shops.
    expect(find.byKey(const Key('active_location_label')), findsOneWidget);
    expect(find.text('Near Taungoo • Bago Region'), findsOneWidget);
    expect(
      find.byKey(const Key('weather_change_location_link')),
      findsOneWidget,
    );
    expect(find.text('35.0 °C'), findsOneWidget);
    expect(find.textContaining('Clear and dry'), findsOneWidget);
    expect(find.textContaining('Very hot'), findsOneWidget);
    expect(find.byKey(const Key('nearby_shops_strip')), findsOneWidget);
    expect(find.text('Top shops near Taungoo'), findsOneWidget);
    expect(find.byKey(const Key('nearby_shop_s-taungoo')), findsOneWidget);

    for (final key in [
      'disease_scan_button',
      'quick_buy_inputs_button',
      'quick_sell_produce_button',
      'quick_records_button',
      'voice_talker_button',
    ]) {
      expect(find.byKey(Key(key)), findsOneWidget, reason: key);
    }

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
    expect(find.text('Farm shops & products'), findsOneWidget);
    expect(find.byKey(const Key('open_orders_button')), findsOneWidget);
    expect(find.byKey(const Key('shops_filters_button')), findsOneWidget);
    expect(find.byKey(const Key('nearby_shops_strip')), findsOneWidget);
    expect(find.text('Fungicide Plus'), findsOneWidget);
    expect(find.text('Urea Fertilizer'), findsOneWidget);

    // Filters sheet: apply in-stock + category, then clear.
    await _safeTap(tester, find.byKey(const Key('shops_filters_button')));
    expect(tester.takeException(), isNull);
    expect(find.text('Filters & sorting'), findsOneWidget);
    expect(find.byKey(const Key('filter_in_stock_chip')), findsOneWidget);
    expect(find.byKey(const Key('reset_filters_button')), findsOneWidget);

    await _safeTap(tester, find.byKey(const Key('filter_in_stock_chip')));
    await _safeTap(tester, find.widgetWithText(ChoiceChip, 'မှိုသတ်ဆေး'));
    await _safeTap(tester, find.byKey(const Key('apply_filters_button')));
    expect(tester.takeException(), isNull);

    expect(find.text('Filters (2)'), findsOneWidget);
    expect(find.widgetWithText(InputChip, 'In stock'), findsOneWidget);
    expect(find.widgetWithText(InputChip, 'မှိုသတ်ဆေး'), findsOneWidget);
    expect(find.byKey(const Key('clear_filters_button')), findsOneWidget);
    expect(find.text('Fungicide Plus'), findsOneWidget);
    expect(find.text('Urea Fertilizer'), findsNothing);

    await _safeTap(tester, find.byKey(const Key('clear_filters_button')));
    expect(tester.takeException(), isNull);
    expect(find.text('Filters'), findsOneWidget);
    expect(find.byKey(const Key('clear_filters_button')), findsNothing);
    expect(find.text('Fungicide Plus'), findsOneWidget);
    expect(find.text('Urea Fertilizer'), findsOneWidget);
  });

  testWidgets('Shops tab switches mode and filters by area', (tester) async {
    await _pumpHome(tester, localeCode: 'en');
    await _safeTap(tester, find.byKey(const Key('quick_buy_inputs_button')));
    expect(tester.takeException(), isNull);

    await _safeTap(tester, find.text('Shops (2)'));
    expect(tester.takeException(), isNull);
    expect(find.text('2 shops'), findsOneWidget);

    await _safeTap(tester, find.byKey(const Key('shops_filters_button')));
    expect(find.text('Town or city'), findsOneWidget);
    await _safeTap(tester, find.widgetWithText(ChoiceChip, 'Mandalay'));
    await _safeTap(tester, find.byKey(const Key('apply_filters_button')));
    expect(tester.takeException(), isNull);

    expect(find.text('Filters (1)'), findsOneWidget);
    expect(find.widgetWithText(InputChip, 'Mandalay'), findsOneWidget);
    expect(find.text('1 shop'), findsOneWidget);

    await _safeTap(tester, find.byKey(const Key('clear_filters_button')));
    expect(tester.takeException(), isNull);
    expect(find.text('Filters'), findsOneWidget);
    expect(find.text('2 shops'), findsOneWidget);
  });

  testWidgets('Burmese Home and Shops layouts fit 360px without overflow', (
    tester,
  ) async {
    await _pumpHome(tester, localeCode: 'my');
    expect(tester.takeException(), isNull);

    expect(find.text('တောင်ငူ အနီး • ပဲခူးတိုင်းဒေသကြီး'), findsOneWidget);
    expect(find.text('တောင်ငူ အနီး ဆိုင်များ'), findsOneWidget);
    expect(find.byKey(const Key('nearby_shop_s-taungoo')), findsOneWidget);
    expect(find.byKey(const Key('quick_buy_inputs_button')), findsOneWidget);

    await _safeTap(tester, find.byKey(const Key('quick_buy_inputs_button')));
    expect(tester.takeException(), isNull);
    expect(find.text('လယ်ယာဆိုင်များနှင့် ပစ္စည်းများ'), findsOneWidget);
    expect(find.byKey(const Key('open_orders_button')), findsOneWidget);
    expect(find.byKey(const Key('shops_filters_button')), findsOneWidget);

    await _safeTap(tester, find.byKey(const Key('shops_filters_button')));
    expect(tester.takeException(), isNull);
    expect(find.text('စစ်ထုတ်ခြင်းနှင့် စီစဉ်ခြင်း'), findsOneWidget);

    await _safeTap(tester, find.byKey(const Key('filter_in_stock_chip')));
    await _safeTap(tester, find.byKey(const Key('apply_filters_button')));
    expect(tester.takeException(), isNull);
    expect(find.text('စစ်ထုတ်မှုများ (1)'), findsOneWidget);
    expect(find.widgetWithText(InputChip, 'လက်ကျန်ရှိ'), findsOneWidget);

    await _safeTap(tester, find.byKey(const Key('clear_filters_button')));
    expect(tester.takeException(), isNull);
    expect(find.text('စစ်ထုတ်မှုများ'), findsOneWidget);
  });
}

import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_map/flutter_map.dart';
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
import 'package:taung_thu_meit_swe/features/market/market_map_screen.dart';
import 'package:taung_thu_meit_swe/features/observations/observations_controller.dart';
import 'package:taung_thu_meit_swe/features/shops/shops_tab.dart';
import 'package:taung_thu_meit_swe/l10n/app_localizations.dart';

final Uint8List _transparentPng = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNkYAAAAAYAAjCB0C8AAAAASUVORK5CYII=',
);

class _MemoryTileProvider extends TileProvider {
  @override
  ImageProvider getImage(TileCoordinates coordinates, TileLayer options) =>
      MemoryImage(_transparentPng);
}

class _MapCall {
  const _MapCall({
    required this.shopId,
    required this.latitude,
    required this.longitude,
    required this.originLatitude,
    required this.originLongitude,
  });

  final String shopId;
  final double latitude;
  final double longitude;
  final double? originLatitude;
  final double? originLongitude;
}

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
      Product(
        id: 'p3',
        name: 'Insect Spray',
        category: 'ပိုးသတ်ဆေး',
        price: 9000,
        stock: 5,
        unit: 'bottle',
        shopId: 's-taungoo',
      ),
      Product(
        id: 'p4',
        name: 'Organic Compost',
        category: 'ဓာတ်မြေဩဇာ',
        price: 15000,
        stock: 8,
        unit: 'bag',
        shopId: 's-mandalay',
      ),
      Product(
        id: 'p5',
        name: 'Seed Treatment',
        category: 'မှိုသတ်ဆေး',
        price: 11000,
        stock: 2,
        unit: 'pack',
        shopId: 's-taungoo',
      ),
      Product(
        id: 'p6',
        name: 'Water Saver Granules',
        category: 'ဓာတ်မြေဩဇာ',
        price: 18000,
        stock: 3,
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
      Shop(
        id: 's-nowhere',
        name: 'No GPS Shop',
        township: 'Taungoo Township',
        status: 'verified',
      ),
    ],
  );
}

ShopCatalog _cardCatalog() {
  return ShopCatalog(
    products: [
      Product(
        id: 'card_typical',
        name: 'Urea',
        price: 500,
        stock: 2,
        shopId: 's-card',
      ),
      Product(
        id: 'card_long',
        name: 'မြေဩဇာအစုံအလင်နှင့်ကာကွယ်ဆေး',
        price: 0,
        stock: 3,
        shopId: 's-card',
      ),
      Product(
        id: 'card_oos',
        name: 'Seeds',
        price: 500,
        stock: 0,
        shopId: 's-card',
      ),
    ],
    shops: [Shop(id: 's-card', name: 'Agro', status: 'verified')],
  );
}

ShopCatalog _gridCatalog() {
  return ShopCatalog(
    products: [
      for (var i = 1; i <= 6; i++)
        Product(
          id: 'g$i',
          name: i == 6 ? 'Seeds' : 'Urea',
          price: 500,
          stock: i == 6 ? 0 : 4,
          unit: i == 6 ? null : 'bag',
          shopId: 's-card',
        ),
    ],
    shops: [Shop(id: 's-card', name: 'Agro', status: 'verified')],
  );
}

final _hotWeather = WeatherSnapshot(
  temperatureCelsius: 35,
  weatherCode: 0,
  fetchedAt: DateTime.utc(2026, 12, 23),
  rainChancePercent: 10,
);

Future<SharedPreferences> _mockPrefs({String locale = 'en'}) async {
  SharedPreferences.setMockInitialValues({
    'app_locale_code': locale,
    'farm_location_onboarding_done_v1': true,
    'farm_location_is_gps_v1': true,
    'farm_location_region_id_v1': 'bago',
    'farm_location_town_id_v1': 'taungoo',
    'farm_location_lat_v1': 18.942134,
    'farm_location_lng_v1': 96.4378,
  });
  return SharedPreferences.getInstance();
}

Future<void> _pumpShopsTab(
  WidgetTester tester, {
  ShopMapBuilder? mapBuilder,
  String locale = 'en',
  Size size = const Size(360, 800),
  ShopCatalog? catalog,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.binding.setSurfaceSize(size);
  addTearDown(() => tester.binding.setSurfaceSize(null));
  final prefs = await _mockPrefs(locale: locale);
  final resolvedCatalog = catalog ?? _catalog();
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        shopCatalogProvider.overrideWith((ref) async => resolvedCatalog),
        currentWeatherProvider.overrideWith((ref) async => _hotWeather),
      ],
      child: MaterialApp(
        theme: AppTheme.light(languageCode: locale),
        locale: Locale(locale),
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        home: Scaffold(
          body: ShopsTab(topInset: 12, bottomInset: 16, mapBuilder: mapBuilder),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _pumpHomeShell(WidgetTester tester) async {
  tester.view.physicalSize = const Size(360, 800);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.binding.setSurfaceSize(const Size(360, 800));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  final prefs = await _mockPrefs();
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

Future<void> _safeTap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

Finder _shopsScrollable() {
  return find
      .descendant(
        of: find.byKey(const Key('shops_scroll_view')),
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
  testWidgets('pocket command bar stays pinned while catalog scrolls', (
    tester,
  ) async {
    await _pumpShopsTab(tester);
    expect(tester.takeException(), isNull);

    final appBar = find.byKey(const Key('shops_app_bar'));
    expect(appBar, findsOneWidget);
    expect(tester.widget(appBar), isA<FarmGlassSurface>());
    final glass = tester.widget<FarmGlassSurface>(appBar);
    expect(glass.blur, 14);
    expect(glass.glow, isTrue);
    expect(find.byKey(const Key('shops_sticky_bar')), findsNothing);
    expect(find.byKey(const Key('shops_header_card')), findsNothing);
    expect(find.byKey(const Key('shops_weather_tip')), findsNothing);

    // A single compact row keeps the catalog visible.
    expect(tester.getSize(appBar).height, lessThan(80));

    // The refresh spinner appears below the floating command bar instead of
    // behind it, while the header itself stays transparent edge-to-edge.
    final refresh = tester.widget<RefreshIndicator>(
      find.byType(RefreshIndicator),
    );
    expect(refresh.edgeOffset, greaterThan(12 + 58));

    // Offscreen catalog cards are prepared ahead of the viewport, and matte
    // cards skip the per-card ambient glow while scrolling.
    final scrollView = tester.widget<CustomScrollView>(
      find.byKey(const Key('shops_scroll_view')),
    );
    expect(scrollView.scrollCacheExtent, const ScrollCacheExtent.pixels(600));
    final productCards = find.byWidgetPredicate(
      (widget) =>
          widget is FarmCard &&
          (widget.key?.toString().contains('product_card_') ?? false),
    );
    final builtCards = tester.widgetList<FarmCard>(productCards);
    expect(builtCards, isNotEmpty);
    expect(builtCards.every((card) => !card.glow), isTrue);

    // The title lives in the scrolling catalog, not the pinned bar.
    final catalogHeader = find.byKey(const Key('shops_catalog_header'));
    expect(catalogHeader, findsOneWidget);
    expect(
      find.descendant(of: appBar, matching: find.text('Farm shop')),
      findsNothing,
    );
    expect(
      find.descendant(of: catalogHeader, matching: find.text('Farm shop')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: catalogHeader, matching: find.text('6 items')),
      findsOneWidget,
    );

    for (final key in [
      'open_orders_button',
      'shops_mode_products',
      'shops_mode_shops',
      'shops_search_button',
      'shops_filters_button',
    ]) {
      expect(
        find.descendant(of: appBar, matching: find.byKey(Key(key))),
        findsOneWidget,
        reason: key,
      );
    }
    expect(
      find.descendant(of: appBar, matching: find.byType(TextField)),
      findsNothing,
    );

    final initialTop = tester.getTopLeft(appBar).dy;
    expect(initialTop, 12);

    await tester.drag(_shopsScrollable(), const Offset(0, -420));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    final position = tester.state<ScrollableState>(_shopsScrollable()).position;
    expect(position.pixels, greaterThan(200));
    expect(tester.getTopLeft(appBar).dy, closeTo(initialTop, 0.5));
    // The compact bar stays on screen; the catalog title scrolls away.
    expect(appBar.hitTestable(), findsOneWidget);
    expect(catalogHeader.hitTestable(), findsNothing);
    expect(
      find
          .descendant(
            of: appBar,
            matching: find.byKey(const Key('shops_filters_button')),
          )
          .hitTestable(),
      findsOneWidget,
    );

    // Search swaps the mode toggle for an inline field in the same row.
    final baseHeight = tester.getSize(appBar).height;
    await tester.tap(find.byKey(const Key('shops_search_button')));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    final searchField = find.byKey(const Key('shops_search_field'));
    expect(searchField, findsOneWidget);
    expect(tester.getSize(appBar).height, closeTo(baseHeight, 0.5));
    expect(find.byKey(const Key('shops_search_close_button')), findsOneWidget);
    expect(find.byKey(const Key('shops_mode_products')), findsNothing);
    expect(
      find.descendant(
        of: appBar,
        matching: find.byKey(const Key('shops_filters_button')),
      ),
      findsOneWidget,
    );
    await tester.enterText(searchField, 'Fungicide');
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('product_card_p1')), findsOneWidget);
    expect(find.byKey(const Key('product_card_p2')), findsNothing);

    await tester.tap(find.byKey(const Key('shops_search_close_button')));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.byKey(const Key('shops_search_field')), findsNothing);
    expect(find.byKey(const Key('shops_mode_products')), findsOneWidget);
    expect(tester.getSize(appBar).height, closeTo(baseHeight, 0.5));

    await tester.drag(_shopsScrollable(), const Offset(0, 520));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(tester.getTopLeft(appBar).dy, closeTo(initialTop, 0.5));
    expect(appBar.hitTestable(), findsOneWidget);
    expect(find.byKey(const Key('product_card_p2')), findsOneWidget);
    expect(
      find.descendant(of: catalogHeader, matching: find.text('6 items')),
      findsOneWidget,
    );
  });

  testWidgets('active filter chips scroll horizontally inside Shops', (
    tester,
  ) async {
    await _pumpHomeShell(tester);
    expect(tester.takeException(), isNull);

    await tester.tap(
      find.descendant(
        of: find.byType(NavigationBar),
        matching: find.byIcon(Icons.storefront_outlined),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    PageView pageView() => tester.widget<PageView>(find.byType(PageView));
    expect(pageView().controller!.page, closeTo(1, 0.001));

    await _safeTap(tester, find.byKey(const Key('shops_filters_button')));
    await _safeTap(tester, find.byKey(const Key('filter_in_stock_chip')));
    await _safeTap(tester, find.widgetWithText(ChoiceChip, 'မှိုသတ်ဆေး'));
    await _safeTap(
      tester,
      find.widgetWithText(ChoiceChip, 'Price: high to low'),
    );
    await _safeTap(tester, find.byKey(const Key('apply_filters_button')));
    expect(tester.takeException(), isNull);
    final appBar = find.byKey(const Key('shops_app_bar'));
    final badge = find.byKey(const Key('shops_filter_badge'));
    expect(badge, findsOneWidget);
    expect(
      find.descendant(of: badge, matching: find.text('3')),
      findsOneWidget,
    );
    expect(find.descendant(of: appBar, matching: badge), findsOneWidget);
    expect(find.byKey(const Key('clear_filters_button')), findsOneWidget);
    // The bar grows only by the compact chip row (~104px total).
    expect(tester.getSize(appBar).height, lessThan(120));

    final strip = find.byKey(const Key('shops_active_filters_strip'));
    expect(strip, findsOneWidget);
    expect(find.widgetWithText(InputChip, 'In stock'), findsOneWidget);
    expect(find.widgetWithText(InputChip, 'မှိုသတ်ဆေး'), findsOneWidget);
    expect(
      find.widgetWithText(InputChip, 'Price: high to low'),
      findsOneWidget,
    );

    final stripScrollable = find.descendant(
      of: strip,
      matching: find.byType(Scrollable),
    );
    expect(stripScrollable, findsOneWidget);
    final stripPosition = tester
        .state<ScrollableState>(stripScrollable)
        .position;
    expect(stripPosition.maxScrollExtent, greaterThan(0));

    await tester.drag(strip, const Offset(-140, 0));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(stripPosition.pixels, greaterThan(0));
    // Dragging the chip strip must not page over to Market.
    expect(pageView().controller!.page, closeTo(1, 0.001));

    // Chips stay pinned with the sticky bar while the catalog scrolls.
    await tester.drag(_shopsScrollable(), const Offset(0, -320));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(strip.hitTestable(), findsOneWidget);
    expect(tester.getTopLeft(find.byKey(const Key('shops_app_bar'))).dy, 8);
    expect(pageView().controller!.page, closeTo(1, 0.001));
  });

  testWidgets(
    'shop cards and detail sheet open the map route with farm origin',
    (tester) async {
      final calls = <_MapCall>[];
      await _pumpShopsTab(
        tester,
        mapBuilder:
            (
              context,
              shop,
              latitude,
              longitude,
              originLatitude,
              originLongitude,
            ) {
              calls.add(
                _MapCall(
                  shopId: shop.id,
                  latitude: latitude,
                  longitude: longitude,
                  originLatitude: originLatitude,
                  originLongitude: originLongitude,
                ),
              );
              return MarketMapScreen(
                latitude: latitude,
                longitude: longitude,
                title: shop.name,
                originLatitude: originLatitude,
                originLongitude: originLongitude,
                tileProvider: _MemoryTileProvider(),
              );
            },
      );
      expect(tester.takeException(), isNull);

      await _safeTap(tester, find.byKey(const Key('shops_mode_shops')));
      expect(tester.takeException(), isNull);

      final cardMapButton = find.byKey(const Key('shop_map_s-taungoo'));
      await _scrollShopsTo(tester, cardMapButton);
      expect(cardMapButton.hitTestable(), findsOneWidget);
      await tester.tap(cardMapButton);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.byKey(const Key('market_map_screen')), findsOneWidget);
      expect(find.byType(FlutterMap), findsOneWidget);
      expect(
        find.byKey(const ValueKey('market_map_origin_marker')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('market_map_route_polyline')),
        findsOneWidget,
      );
      expect(find.byKey(const ValueKey('market_map_distance')), findsOneWidget);
      expect(find.text('Taungoo Agro'), findsOneWidget);
      expect(calls, hasLength(1));
      expect(calls.single.shopId, 's-taungoo');
      expect(calls.single.latitude, 18.9435);
      expect(calls.single.longitude, 96.4340);
      expect(calls.single.originLatitude, 18.942134);
      expect(calls.single.originLongitude, 96.4378);

      await tester.tap(find.byType(FarmBackButton));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('market_map_screen')), findsNothing);
      expect(find.byKey(const Key('shops_app_bar')), findsOneWidget);

      final detailButton = find.byKey(const Key('view_products_s-taungoo'));
      await _scrollShopsTo(tester, detailButton);
      await tester.tap(detailButton);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.byKey(const Key('shops_shop_detail_sheet')), findsOneWidget);
      final sheetMapButton = find.byKey(const Key('shop_map_detail_s-taungoo'));
      expect(sheetMapButton, findsOneWidget);
      expect(sheetMapButton.hitTestable(), findsOneWidget);
      await tester.tap(sheetMapButton);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.byKey(const Key('market_map_screen')), findsOneWidget);
      expect(calls, hasLength(2));
      expect(calls.last.shopId, 's-taungoo');
      expect(calls.last.originLatitude, 18.942134);
      await tester.tap(find.byType(FarmBackButton));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('shops_shop_detail_sheet')), findsOneWidget);
      await tester.tap(find.byTooltip('Close'));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('shops_shop_detail_sheet')), findsNothing);

      // Shops without coordinates hide both map entry points.
      final noGpsCard = find.byKey(const Key('shop_card_s-nowhere'));
      await _scrollShopsTo(tester, noGpsCard);
      expect(find.byKey(const Key('shop_map_s-nowhere')), findsNothing);
      final noGpsProducts = find.byKey(const Key('view_products_s-nowhere'));
      expect(noGpsProducts, findsOneWidget);
      await tester.tap(noGpsProducts);
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('shops_shop_detail_sheet')), findsOneWidget);
      expect(find.byKey(const Key('shop_map_detail_s-nowhere')), findsNothing);
      expect(calls, hasLength(2));
    },
  );

  for (final locale in ['en', 'my']) {
    testWidgets(
      'compact product list cards fit 360px with calm hierarchy ($locale)',
      (tester) async {
        await _pumpShopsTab(tester, locale: locale, catalog: _cardCatalog());
        expect(tester.takeException(), isNull);

        final colors = AppColors.light;
        final typical = find.byKey(const Key('product_card_card_typical'));
        final longCard = find.byKey(const Key('product_card_card_long'));
        final oos = find.byKey(const Key('product_card_card_oos'));
        expect(typical, findsOneWidget);
        expect(longCard, findsOneWidget);
        expect(oos, findsOneWidget);

        final typicalHeight = tester.getSize(typical).height;
        expect(typicalHeight, inInclusiveRange(88, 104));
        final longHeight = tester.getSize(longCard).height;
        expect(longHeight, greaterThan(typicalHeight));
        expect(longHeight, lessThanOrEqualTo(138));

        final card = tester.widget<FarmCard>(typical);
        expect(card.color, colors.matteCardSurface);
        expect(card.borderColor, colors.borderSubtle);
        expect(card.blur, 0);
        expect(card.glow, isFalse);
        expect(
          find.descendant(of: typical, matching: find.byType(BackdropFilter)),
          findsNothing,
        );
        final ink = tester.widget<Ink>(
          find.descendant(of: typical, matching: find.byType(Ink)).first,
        );
        final decoration = ink.decoration! as BoxDecoration;
        expect(decoration.color, colors.matteCardSurface);
        expect(decoration.gradient, isNull);
        final shadows = tester
            .widgetList<DecoratedBox>(
              find.descendant(of: typical, matching: find.byType(DecoratedBox)),
            )
            .map((box) => box.decoration)
            .whereType<BoxDecoration>()
            .expand((d) => d.boxShadow ?? const <BoxShadow>[])
            .toList();
        expect(shadows, isEmpty);

        final name = tester.widget<Text>(
          find.descendant(of: typical, matching: find.text('Urea')),
        );
        expect(name.style?.fontSize, 15.5);
        expect(name.style?.fontWeight, FontWeight.w700);
        expect(name.style?.color, colors.textMain);
        final price = tester.widget<Text>(
          find.descendant(of: typical, matching: find.text('500 MMK')),
        );
        expect(price.style?.fontSize, 18);
        expect(price.style?.fontWeight, FontWeight.w700);
        expect(price.style?.color, colors.accentHarvest);
        final shop = tester.widget<Text>(
          find.descendant(of: typical, matching: find.text('Agro')),
        );
        expect(shop.style?.fontSize, 12.5);
        expect(shop.style?.fontWeight, FontWeight.w500);
        final stockLabel = locale == 'my' ? 'လက်ကျန် 2' : '2 in stock';
        final stock = tester.widget<Text>(
          find.descendant(of: typical, matching: find.text(stockLabel)),
        );
        expect(stock.style?.fontSize, 11.5);
        expect(stock.style?.fontWeight, FontWeight.w600);

        final buy = find.byKey(const Key('buy_product_card_typical'));
        expect(tester.getSize(buy), const Size(48, 48));
        final buyButton = tester.widget<IconButton>(buy);
        expect(buyButton.onPressed, isNotNull);
        expect(buyButton.tooltip, locale == 'my' ? 'ယခုဝယ်မည်' : 'Buy now');
        expect(
          find.descendant(
            of: typical,
            matching: find.byTooltip(locale == 'my' ? 'ယခုဝယ်မည်' : 'Buy now'),
          ),
          findsOneWidget,
        );

        final oosLabel = locale == 'my' ? 'လက်ကျန်မရှိ' : 'Out of stock';
        final oosTexts = tester.widgetList<Text>(
          find.descendant(of: oos, matching: find.text(oosLabel)),
        );
        expect(
          oosTexts
              .where(
                (text) =>
                    text.style?.fontSize == 12 &&
                    text.style?.fontWeight == FontWeight.w700,
              )
              .length,
          1,
        );
        final oosBuy = find.byKey(const Key('buy_product_card_oos'));
        expect(tester.getSize(oosBuy), const Size(48, 48));
        final oosButton = tester.widget<IconButton>(oosBuy);
        expect(oosButton.onPressed, isNull);
        expect(oosButton.tooltip, oosLabel);

        expect(tester.takeException(), isNull);
      },
    );
  }

  for (final (width, columns) in [(720.0, 2), (860.0, 3), (1100.0, 4)]) {
    testWidgets('product grid uses $columns columns at ${width.toInt()}px', (
      tester,
    ) async {
      await _pumpShopsTab(
        tester,
        size: Size(width, 900),
        catalog: _gridCatalog(),
      );
      expect(tester.takeException(), isNull);

      final colors = AppColors.light;
      final grid = tester.widget<SliverGrid>(find.byType(SliverGrid));
      final delegate =
          grid.gridDelegate as SliverGridDelegateWithFixedCrossAxisCount;
      expect(delegate.crossAxisCount, columns);
      expect(delegate.mainAxisExtent, 244);

      final rects = <Rect>[];
      for (var i = 1; i <= 6; i++) {
        final finder = find.byKey(Key('product_card_g$i'));
        if (finder.evaluate().isEmpty) continue;
        rects.add(tester.getRect(finder));
      }
      final minTop = rects
          .map((rect) => rect.top)
          .reduce((a, b) => a < b ? a : b);
      final firstRowCount = rects
          .where((rect) => (rect.top - minTop).abs() < 0.5)
          .length;
      expect(firstRowCount, columns);

      final cardFinder = find.byKey(const Key('product_card_g1'));
      expect(cardFinder, findsOneWidget);
      expect(tester.getSize(cardFinder).height, 244);
      final card = tester.widget<FarmCard>(cardFinder);
      expect(card.color, colors.matteCardSurface);
      expect(card.borderColor, colors.borderSubtle);
      expect(card.blur, 0);
      expect(card.glow, isFalse);
      expect(
        find.descendant(of: cardFinder, matching: find.byType(BackdropFilter)),
        findsNothing,
      );
      final ink = tester.widget<Ink>(
        find.descendant(of: cardFinder, matching: find.byType(Ink)).first,
      );
      final decoration = ink.decoration! as BoxDecoration;
      expect(decoration.color, colors.matteCardSurface);
      expect(decoration.gradient, isNull);
      expect(
        find.descendant(
          of: cardFinder,
          matching: find.byWidgetPredicate(
            (widget) => widget is SizedBox && widget.height == 104,
          ),
        ),
        findsOneWidget,
      );

      final name = tester.widget<Text>(
        find.descendant(of: cardFinder, matching: find.text('Urea')),
      );
      expect(name.style?.fontSize, 14.5);
      expect(name.style?.fontWeight, FontWeight.w700);
      final price = tester.widget<Text>(
        find.descendant(of: cardFinder, matching: find.text('500 MMK')),
      );
      expect(price.style?.fontSize, 17);
      expect(price.style?.fontWeight, FontWeight.w700);
      expect(price.style?.color, colors.accentHarvest);
      final shop = tester.widget<Text>(
        find.descendant(of: cardFinder, matching: find.text('Agro')),
      );
      expect(shop.style?.fontSize, 12);
      expect(shop.style?.fontWeight, FontWeight.w500);
      final stock = tester.widget<Text>(
        find.descendant(of: cardFinder, matching: find.text('4 bag')),
      );
      expect(stock.style?.fontSize, 11);
      expect(stock.style?.fontWeight, FontWeight.w600);

      final buy = find.byKey(const Key('buy_product_g1'));
      expect(tester.getSize(buy), const Size(48, 48));
      expect(tester.widget<IconButton>(buy).onPressed, isNotNull);
      expect(tester.widget<IconButton>(buy).tooltip, 'Buy now');

      final oos = find.byKey(const Key('product_card_g6'));
      expect(oos, findsOneWidget);
      final oosText = tester.widget<Text>(
        find.descendant(of: oos, matching: find.text('Out of stock')),
      );
      expect(oosText.style?.fontSize, 12);
      expect(oosText.style?.fontWeight, FontWeight.w700);
      final oosBuy = find.byKey(const Key('buy_product_g6'));
      expect(tester.getSize(oosBuy), const Size(48, 48));
      expect(tester.widget<IconButton>(oosBuy).onPressed, isNull);

      expect(tester.takeException(), isNull);
    });
  }
}

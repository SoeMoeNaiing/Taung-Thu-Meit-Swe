import 'dart:typed_data';

import 'package:appwrite/models.dart' as models;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:taung_thu_meit_swe/core/i18n/locale_controller.dart';
import 'package:taung_thu_meit_swe/core/models/weather_snapshot.dart';
import 'package:taung_thu_meit_swe/core/services/backend/announcements_repository.dart';
import 'package:taung_thu_meit_swe/core/services/backend/public_api_models.dart';
import 'package:taung_thu_meit_swe/core/services/disease/disease_data_service.dart';
import 'package:taung_thu_meit_swe/core/services/shops/nearby_shops_service.dart';
import 'package:taung_thu_meit_swe/core/services/shops/shop_catalog.dart';
import 'package:taung_thu_meit_swe/core/services/sync/pending_sync_provider.dart';
import 'package:taung_thu_meit_swe/core/services/weather/weather_provider.dart';
import 'package:taung_thu_meit_swe/core/theme/app_theme.dart';
import 'package:taung_thu_meit_swe/core/widgets/farm_ui_kit.dart';
import 'package:taung_thu_meit_swe/features/home/home_screen.dart';
import 'package:taung_thu_meit_swe/features/market/market_repository.dart';
import 'package:taung_thu_meit_swe/features/observations/observations_controller.dart';
import 'package:taung_thu_meit_swe/l10n/app_localizations.dart';

class _EmptyMarket implements MarketRepository {
  @override
  bool owns(models.Row row) => false;

  @override
  Future<List<models.Row>> list() async => const [];

  @override
  Future<MarketPage> listPage({String? cursor, int limit = 12}) async =>
      const MarketPage(rows: [], hasMore: false, nextCursor: null);

  @override
  Future<Uint8List> photo(String id) => throw UnimplementedError();

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

List<NearbyShop> _nearbyShops() => [
  for (var i = 0; i < 5; i++)
    NearbyShop(
      shop: Shop(
        id: 'nearby-$i',
        name: 'Agro Shop $i',
        township: 'Taungoo',
        lat: 18.94 + i * 0.01,
        lng: 96.43 + i * 0.01,
        status: 'verified',
      ),
      products: const [],
      inStockCount: i + 1,
      score: 10.0 - i,
      distanceKm: 1.0 + i,
    ),
];

Future<void> _pumpShell(
  WidgetTester tester, {
  bool onboarded = true,
  String locale = 'en',
  int extraPending = 0,
}) async {
  tester.view.physicalSize = const Size(360, 800);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.binding.setSurfaceSize(const Size(360, 800));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  SharedPreferences.setMockInitialValues({
    'app_locale_code': locale,
    if (onboarded) ...{
      'farm_location_onboarding_done_v1': true,
      'farm_location_is_gps_v1': true,
      'farm_location_region_id_v1': 'bago',
      'farm_location_town_id_v1': 'taungoo',
      'farm_location_lat_v1': 18.942134,
      'farm_location_lng_v1': 96.4378,
    },
  });
  final prefs = await SharedPreferences.getInstance();
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        userObservationsStreamProvider.overrideWith((_) => Stream.value([])),
        extraPendingSyncCountProvider.overrideWith((ref) async => extraPending),
        shopCatalogProvider.overrideWith(
          (ref) async => const ShopCatalog(products: [], shops: []),
        ),
        nearbyShopsProvider.overrideWith(
          (ref) => AsyncValue<List<NearbyShop>>.data(_nearbyShops()),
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
        marketProvider.overrideWithValue(_EmptyMarket()),
      ],
      child: MaterialApp(
        theme: AppTheme.light(languageCode: locale),
        locale: Locale(locale),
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

Finder _homeVerticalScrollable() => find
    .descendant(
      of: find
          .descendant(
            of: find.byType(HomeScreen),
            matching: find.byType(ListView),
          )
          .first,
      matching: find.byType(Scrollable),
    )
    .first;

void main() {
  testWidgets(
    'swiping the pager switches tabs and slides the glass highlight',
    (tester) async {
      await _pumpShell(tester);
      expect(tester.takeException(), isNull);

      final nav = tester.widget<NavigationBar>(find.byType(NavigationBar));
      expect(nav.selectedIndex, 0);
      expect(nav.indicatorColor, Colors.transparent);
      expect(
        Theme.of(tester.element(find.byType(NavigationBar)))
            .navigationBarTheme
            .indicatorColor,
        Colors.transparent,
      );

      final indicator = find.byKey(const Key('farm_bottom_nav_indicator'));
      expect(indicator, findsOneWidget);
      expect(tester.widget(indicator), isA<FarmGlassSurface>());
      expect(tester.widget<FarmGlassSurface>(indicator).blur, 8);
      final homeIndicatorX = tester.getCenter(indicator).dx;

      await tester.fling(find.byType(PageView), const Offset(-240, 0), 1200);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.byKey(const Key('shops_app_bar')), findsOneWidget);
      expect(find.byKey(const Key('home_disease_hero')), findsNothing);
      expect(find.byKey(const Key('home_top_bar')), findsNothing);
      expect(
        tester.widget<NavigationBar>(find.byType(NavigationBar)).selectedIndex,
        1,
      );
      final shopsIndicatorX = tester.getCenter(indicator).dx;
      expect(shopsIndicatorX, greaterThan(homeIndicatorX + 20));

      await tester.fling(find.byType(PageView), const Offset(240, 0), 1200);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.byKey(const Key('home_disease_hero')), findsOneWidget);
      expect(find.byKey(const Key('home_top_bar')), findsOneWidget);
      expect(
        tester.widget<NavigationBar>(find.byType(NavigationBar)).selectedIndex,
        0,
      );
      expect(tester.getCenter(indicator).dx, closeTo(homeIndicatorX, 1.0));
    },
  );

  testWidgets('tapping animates the highlight', (tester) async {
    await _pumpShell(tester);
    final indicator = find.byKey(const Key('farm_bottom_nav_indicator'));
    final startX = tester.getCenter(indicator).dx;

    await tester.tap(_navIcon(Icons.storefront_outlined));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 90));
    final midX = tester.getCenter(indicator).dx;
    await tester.pumpAndSettle();
    final endX = tester.getCenter(indicator).dx;
    expect(tester.takeException(), isNull);
    expect(midX, greaterThan(startX + 1));
    expect(midX, lessThan(endX - 1));
    expect(find.byKey(const Key('shops_app_bar')), findsOneWidget);
    expect(
      tester.widget<NavigationBar>(find.byType(NavigationBar)).selectedIndex,
      1,
    );
  });

  testWidgets(
    'dragging the dock follows the finger, scrubs the page and snaps',
    (tester) async {
      await _pumpShell(tester);
      expect(tester.takeException(), isNull);

      final dock = find.byKey(const Key('farm_bottom_nav'));
      final dockRect = tester.getRect(dock);
      final innerLeft = dockRect.left + 3;
      final slot = (dockRect.width - 6) / 4;
      final y = dockRect.center.dy;
      Offset slotCenter(int index) =>
          Offset(innerLeft + slot * (index + 0.5), y);

      final indicator = find.byKey(const Key('farm_bottom_nav_indicator'));
      final homeX = tester.getCenter(indicator).dx;
      final pageView = find.byKey(const Key('home_tab_pager'));
      double page() => tester.widget<PageView>(pageView).controller!.page!;

      final gesture = await tester.startGesture(slotCenter(0));
      await tester.pump();
      await gesture.moveBy(Offset(slot * 0.35, 0));
      await tester.pump();
      final quarterX = tester.getCenter(indicator).dx;
      expect(quarterX, closeTo(homeX + slot * 0.35, 1.0));
      expect(page(), closeTo(0.35, 0.03));
      expect(
        tester.widget<NavigationBar>(find.byType(NavigationBar)).selectedIndex,
        0,
      );

      await gesture.moveBy(Offset(slot * 0.35, 0));
      await tester.pump();
      final threeQuarterX = tester.getCenter(indicator).dx;
      expect(threeQuarterX, closeTo(homeX + slot * 0.70, 1.0));
      expect(page(), closeTo(0.70, 0.03));
      expect(
        tester.widget<NavigationBar>(find.byType(NavigationBar)).selectedIndex,
        1,
      );

      await gesture.up();
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(page(), closeTo(1, 0.001));
      expect(
        tester.widget<NavigationBar>(find.byType(NavigationBar)).selectedIndex,
        1,
      );
      expect(tester.getCenter(indicator).dx, closeTo(slotCenter(1).dx, 1.0));
      expect(find.byKey(const Key('shops_app_bar')), findsOneWidget);

      // The whole drag records exactly one history entry.
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(
        tester.widget<NavigationBar>(find.byType(NavigationBar)).selectedIndex,
        0,
      );
      expect(find.byKey(const Key('home_disease_hero')), findsOneWidget);

      // Moving across multiple slots jumps directly to that tab.
      final jump = await tester.startGesture(slotCenter(0));
      await tester.pump();
      await jump.moveBy(Offset(slot * 2.0, 0));
      await tester.pump();
      expect(page(), closeTo(2, 0.03));
      expect(
        tester.widget<NavigationBar>(find.byType(NavigationBar)).selectedIndex,
        2,
      );
      await jump.up();
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(page(), closeTo(2, 0.001));
      expect(
        tester.widget<NavigationBar>(find.byType(NavigationBar)).selectedIndex,
        2,
      );
      expect(tester.getCenter(indicator).dx, closeTo(slotCenter(2).dx, 1.0));

      // Multi-slot drag also adds only the starting tab once.
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(
        tester.widget<NavigationBar>(find.byType(NavigationBar)).selectedIndex,
        0,
      );
      expect(find.byKey(const Key('home_disease_hero')), findsOneWidget);
    },
  );

  testWidgets('short fast dock flick advances one tab', (tester) async {
    await _pumpShell(tester);
    final dockRect = tester.getRect(find.byKey(const Key('farm_bottom_nav')));
    final innerLeft = dockRect.left + 3;
    final slot = (dockRect.width - 6) / 4;
    final y = dockRect.center.dy;

    final gesture = await tester.startGesture(
      Offset(innerLeft + slot * 0.5, y),
    );
    for (var i = 1; i <= 4; i++) {
      await gesture.moveBy(
        Offset(slot * 0.10, 0),
        timeStamp: Duration(milliseconds: 10 * i),
      );
      await tester.pump(const Duration(milliseconds: 10));
    }
    await gesture.up(timeStamp: const Duration(milliseconds: 50));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(
      tester.widget<NavigationBar>(find.byType(NavigationBar)).selectedIndex,
      1,
    );
  });

  testWidgets(
    'Home keeps its scroll state and inner horizontal strip scrolls',
    (tester) async {
      await _pumpShell(tester);
      final homeScrollable = _homeVerticalScrollable();
      await tester.drag(find.byType(ListView).first, const Offset(0, -260));
      await tester.pumpAndSettle();
      final homePixels = tester
          .state<ScrollableState>(homeScrollable)
          .position
          .pixels;
      expect(homePixels, greaterThan(0));

      await tester.tap(_navIcon(Icons.storefront_outlined));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('shops_app_bar')), findsOneWidget);
      await tester.tap(_navIcon(Icons.home_outlined));
      await tester.pumpAndSettle();
      expect(
        tester
            .state<ScrollableState>(_homeVerticalScrollable())
            .position
            .pixels,
        closeTo(homePixels, 0.5),
      );

      await tester.scrollUntilVisible(
        find.byKey(const Key('nearby_shops_strip')),
        140,
        scrollable: _homeVerticalScrollable(),
      );
      await tester.pumpAndSettle();
      final stripList = find.descendant(
        of: find.byKey(const Key('nearby_shops_strip')),
        matching: find.byType(ListView),
      );
      expect(stripList, findsOneWidget);
      final stripScrollable = find
          .descendant(of: stripList, matching: find.byType(Scrollable))
          .first;
      expect(tester.state<ScrollableState>(stripScrollable).position.pixels, 0);
      await tester.drag(stripList, const Offset(-140, 0));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(
        tester.state<ScrollableState>(stripScrollable).position.pixels,
        greaterThan(0),
      );
      expect(
        tester.widget<NavigationBar>(find.byType(NavigationBar)).selectedIndex,
        0,
      );
      expect(find.byKey(const Key('shops_app_bar')), findsNothing);
    },
  );

  testWidgets('inner Records TabBarView swipes without leaving Records', (
    tester,
  ) async {
    await _pumpShell(tester);
    await tester.tap(_navIcon(Icons.inventory_2_outlined));
    await tester.pumpAndSettle();
    expect(find.byType(TabBarView), findsOneWidget);
    expect(
      tester.widget<NavigationBar>(find.byType(NavigationBar)).selectedIndex,
      3,
    );

    await tester.fling(find.byType(TabBarView), const Offset(-240, 0), 1200);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(
      tester.widget<NavigationBar>(find.byType(NavigationBar)).selectedIndex,
      3,
    );
    expect(find.byKey(const Key('shops_app_bar')), findsNothing);
    expect(find.byKey(const Key('home_disease_hero')), findsNothing);
  });

  testWidgets('swiping between tabs participates in back history', (
    tester,
  ) async {
    await _pumpShell(tester);
    await tester.fling(find.byType(PageView), const Offset(-240, 0), 1200);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('shops_app_bar')), findsOneWidget);

    await tester.binding.handlePopRoute();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 320));
    expect(find.byKey(const Key('home_disease_hero')), findsOneWidget);
    expect(find.byKey(const Key('home_exit_hint')), findsNothing);
    expect(
      tester.widget<NavigationBar>(find.byType(NavigationBar)).selectedIndex,
      0,
    );
  });

  testWidgets(
    'bottom nav highlight and press targets fill each full destination slot',
    (tester) async {
      final semantics = tester.ensureSemantics();
      await _pumpShell(tester);
      expect(tester.takeException(), isNull);

      final dock = find.byKey(const Key('farm_bottom_nav'));
      final dockRect = tester.getRect(dock);
      // 3dp outer padding plus the 1dp painted glass border makes up the
      // inset around the inner slot row.
      final innerLeft = dockRect.left + 4;
      final innerTop = dockRect.top + 4;
      final slotWidth = (dockRect.width - 8) / 4;

      final indicatorFinder = find.byKey(
        const Key('farm_bottom_nav_indicator'),
      );
      expect(indicatorFinder, findsOneWidget);
      final indicator = tester.widget<FarmGlassSurface>(indicatorFinder);
      expect(indicator.radius, 20);
      expect(indicator.blur, 8);
      expect(indicator.shadow, isFalse);
      expect(tester.getSize(indicatorFinder), Size(slotWidth, 68));
      expect(tester.getTopLeft(indicatorFinder), Offset(innerLeft, innerTop));

      final nav = tester.widget<NavigationBar>(find.byType(NavigationBar));
      for (final state in [
        WidgetState.pressed,
        WidgetState.hovered,
        WidgetState.focused,
      ]) {
        expect(
          nav.overlayColor?.resolve({state}),
          Colors.transparent,
          reason: state.toString(),
        );
      }

      final expectedTint = AppColors.light.brandStrong.withValues(alpha: 0.09);
      for (var i = 0; i < 4; i++) {
        final slotFinder = find.byKey(Key('farm_bottom_nav_slot_$i'));
        expect(slotFinder, findsOneWidget);
        expect(
          tester.getRect(slotFinder),
          Rect.fromLTWH(innerLeft + slotWidth * i, innerTop, slotWidth, 68),
        );
        final ink = tester.widget<InkWell>(slotFinder);
        expect(ink.onTap, isNotNull);
        final overlay = ink.overlayColor!;
        expect(overlay.resolve({}), isNull);
        expect(overlay.resolve({WidgetState.pressed}), expectedTint);
        expect(overlay.resolve({WidgetState.hovered}), expectedTint);
        expect(overlay.resolve({WidgetState.focused}), expectedTint);
      }

      final navFinder = find.byType(NavigationBar);
      for (final label in ['Home', 'Shops', 'Market', 'Records']) {
        expect(
          find.descendant(of: navFinder, matching: find.text(label)),
          findsOneWidget,
          reason: label,
        );
        expect(
          find.descendant(
            of: navFinder,
            matching: find.bySemanticsLabel(RegExp(label)),
          ),
          findsOneWidget,
          reason: label,
        );
      }
      expect(
        find.descendant(
          of: navFinder,
          matching: find.bySemanticsLabel(RegExp('^Home')),
        ),
        findsOneWidget,
      );

      final pageView = find.byKey(const Key('home_tab_pager'));
      double page() => tester.widget<PageView>(pageView).controller!.page!;
      Future<void> tapSlotEdge(double x, int expected) async {
        await tester.tapAt(Offset(x, dockRect.center.dy));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(
          tester
              .widget<NavigationBar>(find.byType(NavigationBar))
              .selectedIndex,
          expected,
        );
        expect(page(), closeTo(expected, 0.001));
      }

      await tapSlotEdge(innerLeft + slotWidth + 2, 1);
      await tapSlotEdge(innerLeft + slotWidth * 3 - 2, 2);
      await tapSlotEdge(innerLeft + slotWidth * 4 - 2, 3);
      await tapSlotEdge(innerLeft + 2, 0);
      semantics.dispose();
    },
  );

  testWidgets('records destination keeps its pending badge', (tester) async {
    await _pumpShell(tester, extraPending: 1);
    expect(tester.takeException(), isNull);
    final recordsIcon = _navIcon(Icons.inventory_2_outlined);
    expect(recordsIcon, findsOneWidget);
    final badgeFinder = find.ancestor(
      of: recordsIcon,
      matching: find.byType(Badge),
    );
    expect(badgeFinder, findsOneWidget);
    final badge = tester.widget<Badge>(badgeFinder);
    expect(badge.isLabelVisible, isTrue);
    expect(badge.smallSize, 8);
    expect(badge.backgroundColor, AppColors.light.accentHarvest);
  });

  testWidgets('onboarding location gate stays locked without a pager', (
    tester,
  ) async {
    await _pumpShell(tester, onboarded: false);
    expect(find.byKey(const Key('required_location_gate')), findsOneWidget);
    expect(find.byType(PageView), findsNothing);
    expect(find.byType(NavigationBar), findsNothing);
    expect(tester.takeException(), isNull);
  });
}

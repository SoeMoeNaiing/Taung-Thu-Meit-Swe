import 'dart:convert';
import 'dart:typed_data';

import 'package:appwrite/models.dart' as models;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:taung_thu_meit_swe/core/i18n/locale_controller.dart';
import 'package:taung_thu_meit_swe/core/models/weather_snapshot.dart';
import 'package:taung_thu_meit_swe/core/services/auth/session_provider.dart';
import 'package:taung_thu_meit_swe/core/services/backend/announcements_repository.dart';
import 'package:taung_thu_meit_swe/core/services/backend/public_api_models.dart';
import 'package:taung_thu_meit_swe/core/services/database/app_database.dart';
import 'package:taung_thu_meit_swe/core/services/disease/disease_data_service.dart';
import 'package:taung_thu_meit_swe/core/services/disease/knowledge_repository.dart';
import 'package:taung_thu_meit_swe/core/services/disease/scan_history.dart';
import 'package:taung_thu_meit_swe/core/services/location/myanmar_locations.dart';
import 'package:taung_thu_meit_swe/core/services/ai/disease_detector.dart';
import 'package:taung_thu_meit_swe/core/services/shops/nearby_shops_service.dart';
import 'package:taung_thu_meit_swe/core/services/shops/shop_catalog.dart';
import 'package:taung_thu_meit_swe/core/services/shops/shop_order_repository.dart';
import 'package:taung_thu_meit_swe/core/services/weather/weather_provider.dart';
import 'package:taung_thu_meit_swe/core/theme/app_theme.dart';
import 'package:taung_thu_meit_swe/core/widgets/farm_ui_kit.dart';
import 'package:taung_thu_meit_swe/features/disease/disease_screen.dart';
import 'package:taung_thu_meit_swe/features/home/home_screen.dart';
import 'package:taung_thu_meit_swe/features/market/market_repository.dart';
import 'package:taung_thu_meit_swe/features/market/market_screen.dart';
import 'package:taung_thu_meit_swe/features/observations/observations_controller.dart';
import 'package:taung_thu_meit_swe/features/observations/observations_screen.dart';
import 'package:taung_thu_meit_swe/features/orders/orders_screen.dart';
import 'package:taung_thu_meit_swe/l10n/app_localizations.dart';

import '../helpers/fake_tables_db.dart';

final Uint8List _transparentPng = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNkYAAAAAYAAjCB0C8AAAAASUVORK5CYII=',
);

class _TestUserIdNotifier extends CurrentUserIdNotifier {
  _TestUserIdNotifier(this._id);
  final String _id;

  @override
  String build() => _id;
}

class _FakeOrderRepo implements ShopOrderRepository {
  _FakeOrderRepo(this.orders);
  final List<OrderRow> orders;

  @override
  Future<String> placeOrder({
    required String userId,
    required Shop shop,
    required Product product,
    FarmLocation? location,
    required String farmerPhone,
    int quantity = 1,
  }) => throw UnimplementedError();

  @override
  Future<PlacedOrder> placeOrderReceipt({
    required String userId,
    required Shop shop,
    required Product product,
    FarmLocation? location,
    required String farmerPhone,
    int quantity = 1,
  }) => throw UnimplementedError();

  @override
  Future<OrderRow> cancelOrder({
    required String userId,
    required String rowId,
  }) => throw UnimplementedError();

  @override
  Future<List<OrderRow>> listForUser(String userId, {int limit = 50}) async =>
      orders;

  @override
  Future<OrderPage> listForUserPage(
    String userId, {
    int limit = 20,
    String? cursor,
  }) async {
    var start = 0;
    if (cursor != null && cursor.isNotEmpty) {
      final index = orders.indexWhere((order) => order.id == cursor);
      start = index < 0 ? orders.length : index + 1;
    }
    final end = (start + limit).clamp(0, orders.length);
    final page = orders.sublist(start, end);
    final hasMore = end < orders.length;
    return OrderPage(
      rows: page,
      hasMore: hasMore,
      nextCursor: hasMore && page.isNotEmpty ? page.last.id : null,
    );
  }

  @override
  Future<List<OrderRow>> listForUserAtShop(
    String userId,
    String shopId,
  ) async => orders.where((order) => order.shopId == shopId).toList();
}

class _FakeMarket implements MarketRepository {
  _FakeMarket(this.rows);
  final List<models.Row> rows;

  @override
  bool owns(models.Row row) => false;

  @override
  Future<List<models.Row>> list() async => rows;

  @override
  Future<MarketPage> listPage({String? cursor, int limit = 12}) async =>
      MarketPage(rows: rows, hasMore: false, nextCursor: null);

  @override
  Future<Uint8List> photo(String id) async => _transparentPng;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeKnowledge implements KnowledgeRepository {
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

class _PushHost extends StatelessWidget {
  const _PushHost({required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: Builder(
          builder: (context) => FilledButton(
            key: const Key('open_pushed_screen'),
            onPressed: () =>
                Navigator.of(context)
                    .push(MaterialPageRoute(builder: (_) => child)),
            child: const Text('Open'),
          ),
        ),
      ),
    );
  }
}

Future<void> _setPhoneSize(WidgetTester tester) async {
  const size = Size(360, 800);
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.binding.setSurfaceSize(size);
  addTearDown(() => tester.binding.setSurfaceSize(null));
}

Future<SharedPreferences> _prefsFor(String locale) async {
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

Future<void> _pumpDark(
  WidgetTester tester, {
  required String locale,
  required Widget home,
  required List<Override> overrides,
}) async {
  await tester.pumpWidget(
    ProviderScope(
      overrides: overrides,
      child: MaterialApp(
        theme: AppTheme.dark(languageCode: locale),
        locale: Locale(locale),
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        home: home,
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _openPushed(
  WidgetTester tester, {
  required String locale,
  required Widget child,
  required List<Override> overrides,
}) async {
  await _pumpDark(
    tester,
    locale: locale,
    home: _PushHost(child: child),
    overrides: overrides,
  );
  await tester.tap(find.byKey(const Key('open_pushed_screen')));
  await tester.pumpAndSettle();
  expect(tester.takeException(), isNull);
}

void main() {
  for (final locale in ['en', 'my']) {
    testWidgets('Disease screen is dark-safe at 360px ($locale)', (
      tester,
    ) async {
      await _setPhoneSize(tester);
      final prefs = await _prefsFor(locale);
      await _openPushed(
        tester,
        locale: locale,
        child: const DiseaseScreen(),
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          knowledgeRepositoryProvider.overrideWithValue(_FakeKnowledge()),
        ],
      );

      expect(find.byType(DiseaseScreen), findsOneWidget);
      expect(
        Theme.of(tester.element(find.byType(DiseaseScreen))).brightness,
        Brightness.dark,
      );
      expect(
        MediaQuery.sizeOf(tester.element(find.byType(DiseaseScreen))).width,
        360,
      );
      expect(find.byType(FarmAmbientBackground), findsOneWidget);
      expect(find.byType(FarmGlassSurface), findsOneWidget);
      expect(find.byType(FarmBackButton), findsOneWidget);

      await tester.tap(find.byType(FarmBackButton));
      await tester.pumpAndSettle();
      expect(find.byType(DiseaseScreen), findsNothing);
      expect(find.byKey(const Key('open_pushed_screen')), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('Orders screen is dark-safe at 360px ($locale)', (
      tester,
    ) async {
      await _setPhoneSize(tester);
      final prefs = await _prefsFor(locale);
      final tables = FakeTablesDB()
        ..seedRow('shops', 'shop-1', {
          'name': locale == 'my'
              ? 'တောင်ငူ စိုက်ပျိုးရေးဆိုင်'
              : 'Taungoo Agro',
          'status': 'verified',
        })
        ..seedRow('products', 'product-1', {
          'name': locale == 'my' ? 'မှိုသတ်ဆေးရည်' : 'Fungicide Plus',
          'price': 5000,
          'stock': 5,
          'unit': 'bottle',
          'shopId': 'shop-1',
          'available': true,
        });
      final repo = _FakeOrderRepo([
        const OrderRow(
          id: 'order-1',
          orderId: 'ORD-1',
          ownerUserId: 'farmer-1',
          shopId: 'shop-1',
          itemId: 'product-1',
          quantity: 2,
          totalMmk: 10000,
          status: 'pending',
          createdAt: '2026-12-24T10:00:00.000Z',
          farmerPhone: '0912345678',
          regionId: 'bago',
          townId: 'taungoo',
          queued: true,
        ),
      ]);

      await _openPushed(
        tester,
        locale: locale,
        child: const OrdersScreen(),
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          currentUserIdProvider.overrideWith(
            () => _TestUserIdNotifier('farmer-1'),
          ),
          shopOrderRepositoryProvider.overrideWithValue(repo),
          diseaseDataServiceProvider.overrideWithValue(
            DiseaseDataService(tables),
          ),
        ],
      );

      expect(find.byType(OrdersScreen), findsOneWidget);
      expect(
        Theme.of(tester.element(find.byType(OrdersScreen))).brightness,
        Brightness.dark,
      );
      expect(find.byType(FarmAmbientBackground), findsOneWidget);
      expect(find.byType(FarmGlassSurface), findsOneWidget);
      expect(find.byType(FarmBackButton), findsOneWidget);
      expect(
        find.text(locale == 'my' ? 'မှိုသတ်ဆေးရည်' : 'Fungicide Plus'),
        findsOneWidget,
      );

      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byType(OrdersScreen), findsNothing);
      expect(find.byKey(const Key('open_pushed_screen')), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('Observations screen is dark-safe at 360px ($locale)', (
      tester,
    ) async {
      await _setPhoneSize(tester);
      final prefs = await _prefsFor(locale);
      final result = DiseaseDetection.fromModelJson(
        {
          'plant': 'Rice',
          'isHealthy': false,
          'disease': 'Leaf spot',
          'confidence': 0.81,
          'symptoms': ['Spots'],
          'treatment': 'Recorded advice',
          'prevention': 'Prevention text',
        },
        model: 'test',
        rawResponse: '',
      );
      final note = Observation(
        id: 1,
        remoteId: 'note-1',
        userId: 'farmer-1',
        title: locale == 'my'
            ? 'စပါးခင်းတွင် ရေစီးရေလာ စစ်ဆေးချက် အသေးစိတ်'
            : 'Paddy field walk and water check',
        body: locale == 'my'
            ? 'ရေမြင့်မှု ပုံမှန်အတိုင်း ရှိပြီး အပင်များ ကျန်းမာနေသည်။'
            : 'Water level steady in plot 2 and leaves look healthy.',
        cropType: locale == 'my' ? 'စပါး' : 'paddy',
        createdAt: DateTime.utc(2026, 12, 27, 10),
        updatedAt: DateTime.utc(2026, 12, 27, 10),
        synced: true,
      );

      await _openPushed(
        tester,
        locale: locale,
        child: const ObservationsScreen(),
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          localScansProvider.overrideWith((_) async => [ScanRecord(result)]),
          cloudScansProvider.overrideWith((_) async => const []),
          userObservationsStreamProvider.overrideWith(
            (_) => Stream.value([note]),
          ),
        ],
      );

      expect(find.byType(ObservationsScreen), findsOneWidget);
      expect(
        Theme.of(tester.element(find.byType(ObservationsScreen))).brightness,
        Brightness.dark,
      );
      expect(find.byType(FarmAmbientBackground), findsOneWidget);
      expect(find.byType(FarmGlassSurface), findsOneWidget);
      expect(find.byType(FarmBackButton), findsOneWidget);
      expect(find.text(note.title), findsOneWidget);
      expect(find.text('Rice · Leaf spot'), findsOneWidget);

      await tester.tap(find.text('Rice · Leaf spot'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(
        find.text(locale == 'my' ? 'စစ်ဆေးမှုရလဒ်' : 'Scan result'),
        findsOneWidget,
      );
      expect(find.byType(FarmAmbientBackground), findsOneWidget);

      await tester.tap(find.byType(FarmBackButton));
      await tester.pumpAndSettle();
      expect(find.text(note.title), findsOneWidget);

      await tester.tap(find.text(note.title));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.byIcon(Icons.close), findsOneWidget);
      expect(find.text(note.body), findsWidgets);
      await tester.tap(find.byIcon(Icons.close));
      await tester.pumpAndSettle();

      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byType(ObservationsScreen), findsNothing);
      expect(find.byKey(const Key('open_pushed_screen')), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets(
      'Market tab and Sell screen are dark-safe at 360px with layered back ($locale)',
      (tester) async {
        await _setPhoneSize(tester);
        final prefs = await _prefsFor(locale);
        final product = locale == 'my' ? 'စပါးသီးနှံ' : 'Paddy rice';
        final row = models.Row.fromMap({
          r'$id': 'listing-1',
          r'$sequence': 'listing-1',
          r'$tableId': 'produce_listings',
          r'$databaseId': 'agrilink',
          r'$createdAt': '2026-12-24T10:00:00.000Z',
          r'$updatedAt': '2026-12-24T10:00:00.000Z',
          r'$permissions': const <String>[],
          'data': {
            'product': product,
            'condition': 'dry',
            'price_mmk': 1200,
            'quantity_viss': 5,
            'photo_id': 'listing-1',
            'seller_name': locale == 'my' ? 'ကိုအောင်' : 'Ko Aung',
            'contact': '0912345678',
            'latitude': 18.94,
            'longitude': 96.44,
          },
        });
        final market = _FakeMarket([row]);

        await _pumpDark(
          tester,
          locale: locale,
          home: const HomeScreen(),
          overrides: [
            sharedPreferencesProvider.overrideWithValue(prefs),
            userObservationsStreamProvider.overrideWith(
              (_) => Stream.value([]),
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
                fetchedAt: DateTime.utc(2026, 12, 27),
                rainChancePercent: 20,
              ),
            ),
            announcementsProvider.overrideWith(
              (ref) async => const <Announcement>[],
            ),
            marketProvider.overrideWithValue(market),
          ],
        );
        expect(tester.takeException(), isNull);

        final marketIcon = find.descendant(
          of: find.byType(NavigationBar),
          matching: find.byIcon(Icons.shopping_basket_outlined),
        );
        await tester.tap(marketIcon);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(find.byType(MarketScreen), findsOneWidget);
        expect(find.text(product), findsOneWidget);
        expect(find.byType(MarketBanner), findsOneWidget);

        final banner = find.byType(MarketBanner);
        await tester.ensureVisible(banner);
        await tester.tap(banner);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(find.byType(SellScreen), findsOneWidget);
        expect(
          Theme.of(tester.element(find.byType(SellScreen))).brightness,
          Brightness.dark,
        );
        expect(find.byType(FarmAmbientBackground), findsOneWidget);
        expect(find.byType(FarmGlassSurface), findsOneWidget);
        expect(find.byType(FarmBackButton), findsOneWidget);

        final sellScroll = find
            .descendant(
              of: find.byType(SellScreen),
              matching: find.byType(Scrollable),
            )
            .first;
        await tester.scrollUntilVisible(
          find.text(locale == 'my' ? 'ရောင်းရန် တင်မည်' : 'Publish listing'),
          250,
          scrollable: sellScroll,
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);

        // Back from the Sell route returns to Market, not straight to Home.
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(find.byType(SellScreen), findsNothing);
        expect(find.byType(MarketScreen), findsOneWidget);
        expect(find.byKey(const Key('home_disease_hero')), findsNothing);

        // Back from the Market tab then follows tab history to Home.
        await tester.binding.handlePopRoute();
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 320));
        expect(find.byKey(const Key('home_disease_hero')), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );
  }
}

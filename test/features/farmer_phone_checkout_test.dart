import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:taung_thu_meit_swe/core/i18n/locale_controller.dart';
import 'package:taung_thu_meit_swe/core/services/disease/disease_data_service.dart';
import 'package:taung_thu_meit_swe/core/services/location/myanmar_locations.dart';
import 'package:taung_thu_meit_swe/core/services/shops/farmer_phone.dart';
import 'package:taung_thu_meit_swe/core/services/shops/shop_order_repository.dart';
import 'package:taung_thu_meit_swe/core/theme/app_theme.dart';
import 'package:taung_thu_meit_swe/core/widgets/product_buy_sheet.dart';

class _OrderCall {
  const _OrderCall({
    required this.userId,
    required this.shopId,
    required this.productId,
    required this.farmerPhone,
    required this.quantity,
    required this.location,
  });

  final String userId;
  final String shopId;
  final String productId;
  final String farmerPhone;
  final int quantity;
  final FarmLocation? location;
}

class _FakeOrderRepository implements ShopOrderRepository {
  final calls = <_OrderCall>[];
  bool failWithStockError = false;
  bool failWithRateLimit = false;
  bool failWithQueueFull = false;
  bool returnQueued = false;

  @override
  Future<String> placeOrder({
    required String userId,
    required Shop shop,
    required Product product,
    FarmLocation? location,
    required String farmerPhone,
    int quantity = 1,
  }) async {
    final placed = await placeOrderReceipt(
      userId: userId,
      shop: shop,
      product: product,
      location: location,
      farmerPhone: farmerPhone,
      quantity: quantity,
    );
    return placed.rowId;
  }

  @override
  Future<PlacedOrder> placeOrderReceipt({
    required String userId,
    required Shop shop,
    required Product product,
    FarmLocation? location,
    required String farmerPhone,
    int quantity = 1,
  }) async {
    if (failWithStockError) {
      throw const OrderException('out_of_stock', 'Only 1 left in stock.');
    }
    if (failWithRateLimit) {
      throw const OrderException('rate_limited', 'Too many orders.');
    }
    if (failWithQueueFull) {
      throw const OrderException('queue_full', 'Queue is full.');
    }
    calls.add(
      _OrderCall(
        userId: userId,
        shopId: shop.id,
        productId: product.id,
        farmerPhone: farmerPhone,
        quantity: quantity,
        location: location,
      ),
    );
    final price = product.price ?? 0;
    return PlacedOrder(
      rowId: 'row-${calls.length}',
      orderId: 'ORD-TEST-${calls.length}',
      quantity: quantity,
      totalMmk: (price * quantity).round(),
      unitPrice: price,
      queued: returnQueued,
    );
  }

  @override
  Future<OrderRow> cancelOrder({
    required String userId,
    required String rowId,
  }) => throw UnimplementedError();

  @override
  Future<List<OrderRow>> listForUser(String userId, {int limit = 50}) =>
      throw UnimplementedError();

  @override
  Future<OrderPage> listForUserPage(
    String userId, {
    int limit = 20,
    String? cursor,
  }) => throw UnimplementedError();

  @override
  Future<List<OrderRow>> listForUserAtShop(String userId, String shopId) =>
      throw UnimplementedError();
}

class _BuySheetHarness extends StatelessWidget {
  const _BuySheetHarness({
    required this.product,
    required this.shop,
    this.initialPhone,
  });

  final Product product;
  final Shop shop;
  final String? initialPhone;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: Builder(
          builder: (context) => ElevatedButton(
            key: const Key('open_buy_sheet'),
            onPressed: () => showProductBuySheet(
              context,
              product: product,
              shop: shop,
              initialPhone: initialPhone,
            ),
            child: const Text('Open buy sheet'),
          ),
        ),
      ),
    );
  }
}

final _product = Product(
  id: 'product-1',
  name: 'Fungicide Plus',
  category: 'မှိုသတ်ဆေး',
  price: 5000,
  stock: 5,
  unit: 'bottle',
  shopId: 'shop-1',
);

final _shop = Shop(
  id: 'shop-1',
  name: 'Taungoo Agro',
  township: 'Taungoo Township',
  status: 'verified',
);

Future<SharedPreferences> _openSheet(
  WidgetTester tester, {
  required _FakeOrderRepository repo,
  Map<String, Object> initialPrefs = const {},
  String? initialPhone,
}) async {
  await tester.binding.setSurfaceSize(const Size(420, 900));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  SharedPreferences.setMockInitialValues({
    'app_locale_code': 'en',
    'appwrite_user_id': 'farmer-1',
    ...initialPrefs,
  });
  final prefs = await SharedPreferences.getInstance();
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        shopOrderRepositoryProvider.overrideWithValue(repo),
      ],
      child: MaterialApp(
        theme: AppTheme.light(languageCode: 'en'),
        home: _BuySheetHarness(
          product: _product,
          shop: _shop,
          initialPhone: initialPhone,
        ),
      ),
    ),
  );
  await tester.tap(find.byKey(const Key('open_buy_sheet')));
  await tester.pumpAndSettle();
  return prefs;
}

Future<void> _tapPlaceOrder(WidgetTester tester) async {
  final button = find.text('Place order');
  await tester.ensureVisible(button);
  await tester.pumpAndSettle();
  await tester.tap(button);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('checkout requires a valid phone, then saves and shows it', (
    tester,
  ) async {
    final repo = _FakeOrderRepository();
    final prefs = await _openSheet(tester, repo: repo);

    expect(find.text('Phone number *'), findsOneWidget);
    expect(
      find.text('The shop calls this number to confirm your order.'),
      findsOneWidget,
    );

    // Empty phone is blocked before any order call.
    await _tapPlaceOrder(tester);
    expect(
      find.text('Enter a valid phone number so the shop can contact you.'),
      findsOneWidget,
    );
    expect(repo.calls, isEmpty);
    expect(prefs.getString(kFarmerPhonePrefsKey), isNull);

    // Too-short phone is blocked too.
    await tester.enterText(find.byType(TextField), '12345');
    await _tapPlaceOrder(tester);
    expect(
      find.text('Enter a valid phone number so the shop can contact you.'),
      findsOneWidget,
    );
    expect(repo.calls, isEmpty);
    expect(prefs.getString(kFarmerPhonePrefsKey), isNull);

    // Myanmar digits and separators are normalized for storage/order.
    await tester.enterText(find.byType(TextField), '၀၉ ၁၂၃၄ ၅၆၇၈');
    await _tapPlaceOrder(tester);

    expect(repo.calls, hasLength(1));
    final call = repo.calls.single;
    expect(call.userId, 'farmer-1');
    expect(call.shopId, 'shop-1');
    expect(call.productId, 'product-1');
    expect(call.farmerPhone, '0912345678');
    expect(call.quantity, 1);
    expect(call.location?.townId, 'taungoo');

    expect(find.text('Order placed!'), findsOneWidget);
    expect(find.text('ORD-TEST-1'), findsOneWidget);
    expect(find.text('0912345678'), findsOneWidget);
    expect(find.text('5,000 MMK'), findsOneWidget);
    expect(prefs.getString(kFarmerPhonePrefsKey), '0912345678');
  });

  testWidgets(
    'checkout prefills the remembered phone and keeps quantity changes',
    (tester) async {
      final repo = _FakeOrderRepository();
      final prefs = await _openSheet(
        tester,
        repo: repo,
        initialPrefs: {kFarmerPhonePrefsKey: '09 777 12345'},
      );

      final field = tester.widget<TextField>(find.byType(TextField));
      expect(field.controller?.text, '09 777 12345');

      await tester.tap(find.byIcon(Icons.add));
      await tester.pumpAndSettle();
      await _tapPlaceOrder(tester);

      expect(repo.calls, hasLength(1));
      expect(repo.calls.single.farmerPhone, '0977712345');
      expect(repo.calls.single.quantity, 2);
      expect(find.text('Order placed!'), findsOneWidget);
      expect(find.text('ORD-TEST-1'), findsOneWidget);
      expect(find.text('10,000 MMK'), findsOneWidget);
      expect(prefs.getString(kFarmerPhonePrefsKey), '0977712345');
    },
  );

  testWidgets('offline queued order shows saved-offline success feedback', (
    tester,
  ) async {
    final repo = _FakeOrderRepository()..returnQueued = true;
    final prefs = await _openSheet(
      tester,
      repo: repo,
      initialPrefs: {kFarmerPhonePrefsKey: '0912345678'},
    );

    await _tapPlaceOrder(tester);

    expect(find.text('Order saved offline'), findsOneWidget);
    expect(find.text('Order placed!'), findsNothing);
    expect(
      find.textContaining('sent to the shop automatically'),
      findsOneWidget,
    );
    expect(find.text('ORD-TEST-1'), findsOneWidget);
    expect(find.text('5,000 MMK'), findsOneWidget);
    expect(repo.calls, hasLength(1));
    expect(prefs.getString(kFarmerPhonePrefsKey), '0912345678');
  });

  testWidgets('order failure shows a friendly error and can be retried', (
    tester,
  ) async {
    final repo = _FakeOrderRepository()..failWithStockError = true;
    final prefs = await _openSheet(
      tester,
      repo: repo,
      initialPrefs: {kFarmerPhonePrefsKey: '0955512345'},
    );

    await _tapPlaceOrder(tester);
    expect(find.text('Not enough stock left for this order.'), findsOneWidget);
    expect(find.text('Order placed!'), findsNothing);
    expect(repo.calls, isEmpty);
    expect(prefs.getString(kFarmerPhonePrefsKey), '0955512345');

    repo.failWithStockError = false;
    await _tapPlaceOrder(tester);
    expect(find.text('Order placed!'), findsOneWidget);
    expect(repo.calls, hasLength(1));
    expect(repo.calls.single.farmerPhone, '0955512345');
    expect(prefs.getString(kFarmerPhonePrefsKey), '0955512345');
  });

  testWidgets('rate-limited checkout shows a wait-and-retry message', (
    tester,
  ) async {
    final repo = _FakeOrderRepository()..failWithRateLimit = true;
    await _openSheet(
      tester,
      repo: repo,
      initialPrefs: {kFarmerPhonePrefsKey: '0912345678'},
    );

    await _tapPlaceOrder(tester);

    expect(
      find.text(
        'Too many orders in a short time. Please wait a moment and try again.',
      ),
      findsOneWidget,
    );
    expect(find.text('Order placed!'), findsNothing);
    expect(repo.calls, isEmpty);
  });

  testWidgets('full offline queue asks the farmer to connect first', (
    tester,
  ) async {
    final repo = _FakeOrderRepository()..failWithQueueFull = true;
    await _openSheet(
      tester,
      repo: repo,
      initialPrefs: {kFarmerPhonePrefsKey: '0912345678'},
    );

    await _tapPlaceOrder(tester);

    expect(
      find.text(
        'Too many orders are waiting to sync. Connect to the internet and try again.',
      ),
      findsOneWidget,
    );
    expect(find.text('Order placed!'), findsNothing);
    expect(repo.calls, isEmpty);
  });
}

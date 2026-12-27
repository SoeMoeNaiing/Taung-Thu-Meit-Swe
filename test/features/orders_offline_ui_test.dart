import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:taung_thu_meit_swe/core/i18n/locale_controller.dart';
import 'package:taung_thu_meit_swe/core/services/auth/session_provider.dart';
import 'package:taung_thu_meit_swe/core/services/disease/disease_data_service.dart';
import 'package:taung_thu_meit_swe/core/services/location/myanmar_locations.dart';
import 'package:taung_thu_meit_swe/core/services/shops/shop_order_repository.dart';
import 'package:taung_thu_meit_swe/core/theme/app_theme.dart';
import 'package:taung_thu_meit_swe/features/orders/orders_screen.dart';
import 'package:taung_thu_meit_swe/l10n/app_localizations.dart';

import '../helpers/fake_tables_db.dart';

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
  Future<List<OrderRow>> listForUser(String userId, {int limit = 50}) async =>
      orders;

  @override
  Future<List<OrderRow>> listForUserAtShop(
    String userId,
    String shopId,
  ) async => orders.where((order) => order.shopId == shopId).toList();
}

void main() {
  testWidgets(
    'queued offline order shows a Pending sync pill in order history',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(390, 800));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      SharedPreferences.setMockInitialValues({
        'app_locale_code': 'en',
        kUserIdPrefsKey: 'farmer-1',
      });
      final prefs = await SharedPreferences.getInstance();
      final tables = FakeTablesDB()
        ..seedRow('shops', 'shop-1', {
          'name': 'Taungoo Agro',
          'status': 'verified',
        })
        ..seedRow('products', 'product-1', {
          'name': 'Fungicide Plus',
          'price': 5000,
          'stock': 5,
          'unit': 'bottle',
          'shopId': 'shop-1',
          'available': true,
        });
      final repo = _FakeOrderRepo([
        const OrderRow(
          id: 'order-queued-1',
          orderId: 'ORD-QUEUED-1',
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

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sharedPreferencesProvider.overrideWithValue(prefs),
            shopOrderRepositoryProvider.overrideWithValue(repo),
            diseaseDataServiceProvider.overrideWithValue(
              DiseaseDataService(tables),
            ),
          ],
          child: MaterialApp(
            locale: const Locale('en'),
            supportedLocales: AppLocalizations.supportedLocales,
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            theme: AppTheme.light(languageCode: 'en'),
            home: const OrdersScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.text('1 order'), findsOneWidget);
      expect(find.text('Fungicide Plus'), findsOneWidget);
      expect(find.text('Taungoo Agro'), findsOneWidget);
      expect(find.text('Pending'), findsOneWidget);
      expect(find.text('Pending sync'), findsOneWidget);
      expect(find.text('0912345678'), findsOneWidget);
      expect(find.text('10,000 MMK'), findsNWidgets(2));
    },
  );
}

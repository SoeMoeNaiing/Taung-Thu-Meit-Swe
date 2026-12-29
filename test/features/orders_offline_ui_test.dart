import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:taung_thu_meit_swe/core/i18n/locale_controller.dart';
import 'package:taung_thu_meit_swe/core/services/auth/session_provider.dart';
import 'package:taung_thu_meit_swe/core/services/disease/disease_data_service.dart';
import 'package:taung_thu_meit_swe/core/services/location/myanmar_locations.dart';
import 'package:taung_thu_meit_swe/core/services/shops/shop_order_repository.dart';
import 'package:taung_thu_meit_swe/core/services/storage/appwrite_storage_service.dart';
import 'package:taung_thu_meit_swe/core/theme/app_theme.dart';
import 'package:taung_thu_meit_swe/core/widgets/farm_ui_kit.dart';
import 'package:taung_thu_meit_swe/features/orders/orders_screen.dart';
import 'package:taung_thu_meit_swe/l10n/app_localizations.dart';

import '../helpers/fake_tables_db.dart';

final Uint8List _transparentPng = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNkYAAAAAYAAjCB0C8AAAAASUVORK5CYII=',
);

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
          'imageId': 'image-1',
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
            appwriteFileBytesProvider('image-1')
                .overrideWith((ref) async => _transparentPng),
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

      final list = tester.widget<ListView>(
        find.byKey(const Key('orders_list')),
      );
      expect(list.scrollCacheExtent, const ScrollCacheExtent.pixels(600));
      expect(
        (list.childrenDelegate as SliverChildBuilderDelegate)
            .addAutomaticKeepAlives,
        isFalse,
      );
      final cardFinder = find
          .ancestor(
            of: find.text('Fungicide Plus'),
            matching: find.byType(FarmCard),
          )
          .first;
      final card = tester.widget<FarmCard>(cardFinder);
      expect(card.blur, 0);
      expect(card.glow, isFalse);
      final image = tester.widget<Image>(
        find.descendant(of: cardFinder, matching: find.byType(Image)),
      );
      final resized = image.image as ResizeImage;
      final thumbPx = (64 * tester.view.devicePixelRatio).round();
      expect(resized.width, thumbPx);
      expect(resized.height, thumbPx);
    },
  );

  testWidgets('order history loads more pages as the farmer scrolls', (
    tester,
  ) async {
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
    final orders = [
      for (var i = 0; i < 23; i++)
        OrderRow(
          id: 'order-${i.toString().padLeft(2, '0')}',
          orderId: 'ORD-PAGE-${i.toString().padLeft(2, '0')}',
          ownerUserId: 'farmer-1',
          shopId: 'shop-1',
          itemId: 'product-1',
          quantity: 1,
          totalMmk: 1000,
          status: 'pending',
          createdAt: DateTime.utc(
            2026,
            12,
            1,
          ).add(Duration(hours: 23 - i)).toIso8601String(),
          farmerPhone: '0912345678',
        ),
    ];
    final repo = _FakeOrderRepo(orders);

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

    expect(find.text('20 orders'), findsOneWidget);
    expect(find.text('ORD-PAGE-00'), findsOneWidget);
    expect(find.text('ORD-PAGE-20'), findsNothing);

    await tester.drag(
      find.byKey(const Key('orders_list')),
      const Offset(0, -4000),
    );
    await tester.pumpAndSettle();
    await tester.drag(
      find.byKey(const Key('orders_list')),
      const Offset(0, -4000),
    );
    await tester.pumpAndSettle();
    expect(find.text('ORD-PAGE-22'), findsOneWidget);

    await tester.drag(
      find.byKey(const Key('orders_list')),
      const Offset(0, 6000),
    );
    await tester.pumpAndSettle();
    expect(find.text('23 orders'), findsOneWidget);
  });
}

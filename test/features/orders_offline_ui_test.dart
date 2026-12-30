import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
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
  final List<String> cancelCalls = [];
  Object? cancelError;
  Completer<void>? cancelGate;

  @override
  Future<OrderRow> cancelOrder({
    required String userId,
    required String rowId,
  }) async {
    cancelCalls.add(rowId);
    final gate = cancelGate;
    if (gate != null) await gate.future;
    final error = cancelError;
    if (error != null) throw error;
    final index = orders.indexWhere((order) => order.id == rowId);
    if (index < 0) {
      throw const OrderException('not_found', 'This order no longer exists.');
    }
    final cancelled = orders[index].copyWith(
      status: 'cancelled',
      queued: false,
    );
    orders[index] = cancelled;
    return cancelled;
  }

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

OrderRow _order({
  required String id,
  String? orderId,
  int totalMmk = 5000,
  String status = 'pending',
  bool queued = false,
  int quantity = 2,
  String? farmerPhone = '0912345678',
}) {
  return OrderRow(
    id: id,
    orderId: orderId ?? 'ORD-$id',
    ownerUserId: 'farmer-1',
    shopId: 'shop-1',
    itemId: 'product-1',
    quantity: quantity,
    totalMmk: totalMmk,
    status: status,
    createdAt: '2026-12-24T10:00:00.000Z',
    farmerPhone: farmerPhone,
    regionId: 'bago',
    townId: 'taungoo',
    queued: queued,
  );
}

Future<_FakeOrderRepo> _pumpOrders(
  WidgetTester tester, {
  required List<OrderRow> orders,
  Size size = const Size(360, 800),
  String locale = 'en',
}) async {
  await tester.binding.setSurfaceSize(size);
  addTearDown(() => tester.binding.setSurfaceSize(null));
  SharedPreferences.setMockInitialValues({
    'app_locale_code': locale,
    kUserIdPrefsKey: 'farmer-1',
  });
  final prefs = await SharedPreferences.getInstance();
  final tables = FakeTablesDB()
    ..seedRow('shops', 'shop-1', {'name': 'Taungoo Agro', 'status': 'verified'})
    ..seedRow('products', 'product-1', {
      'name': 'Fungicide Plus',
      'price': 5000,
      'stock': 5,
      'unit': 'bottle',
      'shopId': 'shop-1',
      'available': true,
    });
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
        locale: Locale(locale),
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        theme: AppTheme.light(languageCode: locale),
        home: const OrdersScreen(),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return repo;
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
      expect(
        find.descendant(
          of: find.byKey(const Key('order_card_order-queued-1')),
          matching: find.text('Pending'),
        ),
        findsOneWidget,
      );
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
      final thumbPx = (52 * tester.view.devicePixelRatio).round();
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

    final list = find.byKey(const Key('orders_list'));
    for (var i = 0; i < 8 && find.text('ORD-PAGE-22').evaluate().isEmpty; i++) {
      await tester.drag(list, const Offset(0, -1200));
      await tester.pumpAndSettle();
    }
    expect(find.text('ORD-PAGE-22'), findsOneWidget);

    await tester.drag(list, const Offset(0, 6000));
    await tester.pumpAndSettle();
    expect(find.text('23 orders'), findsOneWidget);
  });

  testWidgets('order cards use matte surface and readable hierarchy', (
    tester,
  ) async {
    await _pumpOrders(
      tester,
      orders: [_order(id: 'order-1', totalMmk: 10000, queued: true)],
    );
    expect(tester.takeException(), isNull);

    final colors = AppColors.light;
    final card = find.byKey(const Key('order_card_order-1'));
    expect(card, findsOneWidget);
    final farmCard = tester.widget<FarmCard>(card);
    expect(farmCard.color, colors.matteCardSurface);
    expect(farmCard.borderColor, colors.borderSubtle);
    expect(farmCard.blur, 0);
    expect(farmCard.glow, isFalse);
    expect(
      find.descendant(of: card, matching: find.byType(BackdropFilter)),
      findsNothing,
    );
    final ink = tester.widget<Ink>(
      find.descendant(of: card, matching: find.byType(Ink)).first,
    );
    final decoration = ink.decoration! as BoxDecoration;
    expect(decoration.color, colors.matteCardSurface);
    expect(decoration.gradient, isNull);
    final shadows = tester
        .widgetList<DecoratedBox>(
          find.descendant(of: card, matching: find.byType(DecoratedBox)),
        )
        .map((box) => box.decoration)
        .whereType<BoxDecoration>()
        .expand((d) => d.boxShadow ?? const <BoxShadow>[])
        .toList();
    expect(shadows, isEmpty);

    final name = tester.widget<Text>(
      find.descendant(of: card, matching: find.text('Fungicide Plus')),
    );
    expect(name.style?.fontSize, 15);
    expect(name.style?.fontWeight, FontWeight.w700);
    expect(name.style?.color, colors.textMain);
    final total = tester.widget<Text>(
      find.descendant(of: card, matching: find.text('10,000 MMK')),
    );
    expect(total.style?.fontSize, 16.5);
    expect(total.style?.fontWeight, FontWeight.w700);
    expect(total.style?.color, colors.accentHarvest);
    final shop = tester.widget<Text>(
      find.descendant(of: card, matching: find.text('Taungoo Agro')),
    );
    expect(shop.style?.fontSize, 12.5);
    final qty = tester.widget<Text>(
      find.descendant(of: card, matching: find.text('2 × bottle')),
    );
    expect(qty.style?.fontSize, 12);
    final phone = tester.widget<Text>(
      find.descendant(of: card, matching: find.text('0912345678')),
    );
    expect(phone.style?.fontSize, 12);
    final pendingPill = tester.widget<Text>(
      find.descendant(of: card, matching: find.text('Pending')),
    );
    expect(pendingPill.style?.fontSize, 11);
    expect(pendingPill.style?.fontWeight, FontWeight.w600);
    final syncPill = tester.widget<Text>(
      find.descendant(of: card, matching: find.text('Pending sync')),
    );
    expect(syncPill.style?.fontSize, 11);
    expect(syncPill.style?.fontWeight, FontWeight.w600);
    expect(tester.takeException(), isNull);
  });

  for (final locale in ['en', 'my']) {
    testWidgets(
      'order IDs wrap fully and copy with confirmation at 360px ($locale)',
      (tester) async {
        final calls = <MethodCall>[];
        final messenger =
            TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
        messenger.setMockMethodCallHandler(SystemChannels.platform, (
          call,
        ) async {
          calls.add(call);
          return null;
        });
        addTearDown(
          () =>
              messenger.setMockMethodCallHandler(SystemChannels.platform, null),
        );

        const longId =
            'ORD-1799999999999-ABCDEF0123456789-EXTRA-LONG-SUFFIX-0123456789';
        await _pumpOrders(
          tester,
          locale: locale,
          orders: [_order(id: 'order-long', orderId: longId)],
        );
        expect(tester.takeException(), isNull);

        final card = find.byKey(const Key('order_card_order-long'));
        final label = locale == 'my' ? 'အော်ဒါ နံပါတ်' : 'Order ID';
        expect(
          find.descendant(of: card, matching: find.text(label)),
          findsOneWidget,
        );
        final idFinder = find.descendant(of: card, matching: find.text(longId));
        expect(idFinder, findsOneWidget);
        final text = tester.widget<Text>(idFinder);
        expect(text.maxLines, isNull);
        expect(text.overflow, TextOverflow.visible);
        expect(text.softWrap, isTrue);
        final style = text.style!;
        expect(style.fontSize, 12.5);
        expect(style.fontWeight, FontWeight.w600);
        expect(style.color, AppColors.light.textMain);
        expect(
          style.fontFeatures,
          contains(const FontFeature.tabularFigures()),
        );
        expect(tester.getSize(idFinder).height, greaterThan(30));

        final copy = find.byKey(const Key('copy_order_id_order-long'));
        expect(tester.getSize(copy), const Size(44, 44));
        final tooltip = locale == 'my'
            ? 'အော်ဒါ နံပါတ် ကူးယူရန်'
            : 'Copy order ID';
        expect(tester.widget<IconButton>(copy).tooltip, tooltip);
        expect(
          find.descendant(of: card, matching: find.byTooltip(tooltip)),
          findsOneWidget,
        );
        await tester.tap(copy);
        await tester.pumpAndSettle();

        final setCalls = calls
            .where((call) => call.method == 'Clipboard.setData')
            .toList();
        expect(setCalls, hasLength(1));
        expect((setCalls.single.arguments as Map)['text'], longId);
        expect(
          find.text(
            locale == 'my' ? 'အော်ဒါ နံပါတ် ကူးယူပြီးပါပြီ' : 'Order ID copied',
          ),
          findsOneWidget,
        );
        expect(tester.takeException(), isNull);
      },
    );
  }

  for (final locale in ['en', 'my']) {
    testWidgets(
      'order filter tabs stay pinned and localize at 360px ($locale)',
      (tester) async {
        await _pumpOrders(
          tester,
          locale: locale,
          orders: [
            for (var i = 0; i < 8; i++) _order(id: 'sticky-$i', totalMmk: 1000),
          ],
        );
        expect(tester.takeException(), isNull);

        final labels = locale == 'my'
            ? {
                'orders_filter_all': 'အားလုံး',
                'orders_filter_pending': 'စောင့်ဆိုင်း',
                'orders_filter_completed': 'ပြီးစီး',
                'orders_filter_cancelled': 'ပယ်ဖျက်',
              }
            : {
                'orders_filter_all': 'All',
                'orders_filter_pending': 'Pending',
                'orders_filter_completed': 'Completed',
                'orders_filter_cancelled': 'Cancelled',
              };
        for (final entry in labels.entries) {
          final tab = find.byKey(Key(entry.key));
          expect(tab, findsOneWidget);
          expect(
            find.descendant(of: tab, matching: find.text(entry.value)),
            findsOneWidget,
          );
          expect(tester.getSize(tab).height, greaterThanOrEqualTo(44));
        }

        final header = find.byKey(const Key('orders_summary_header'));
        expect(header, findsOneWidget);
        expect(tester.getSize(header).height, lessThanOrEqualTo(64));

        final tabBefore = tester
            .getTopLeft(find.byKey(const Key('orders_filter_pending')))
            .dy;
        final headerBefore = tester.getTopLeft(header).dy;
        await tester.drag(
          find.byKey(const Key('orders_list')),
          const Offset(0, -300),
        );
        await tester.pumpAndSettle();
        expect(
          tester.getTopLeft(find.byKey(const Key('orders_filter_pending'))).dy,
          tabBefore,
        );
        expect(tester.getTopLeft(header).dy, headerBefore);

        await tester.tap(find.byKey(const Key('orders_filter_cancelled')));
        await tester.pumpAndSettle();
        final empty = find.byKey(const Key('orders_filter_empty'));
        expect(empty, findsOneWidget);
        expect(
          find.descendant(
            of: empty,
            matching: find.text(
              locale == 'my'
                  ? 'ပယ်ဖျက်ထားသော အော်ဒါ မရှိပါ'
                  : 'No cancelled orders',
            ),
          ),
          findsOneWidget,
        );
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets(
    'order filter tabs classify pending, completed, cancelled and other statuses',
    (tester) async {
      await _pumpOrders(
        tester,
        size: const Size(360, 3000),
        orders: [
          _order(id: 'pending', status: 'pending'),
          _order(id: 'empty-status', status: ''),
          _order(id: 'confirmed', status: 'confirmed'),
          _order(id: 'completed', status: 'completed'),
          _order(id: 'delivered', status: 'delivered'),
          _order(id: 'fulfilled', status: 'fulfilled'),
          _order(id: 'cancelled', status: 'cancelled'),
          _order(id: 'rejected', status: 'rejected'),
          _order(id: 'processing', status: 'processing'),
        ],
      );
      expect(tester.takeException(), isNull);

      const allIds = [
        'pending',
        'empty-status',
        'confirmed',
        'completed',
        'delivered',
        'fulfilled',
        'cancelled',
        'rejected',
        'processing',
      ];
      void expectVisible(Set<String> visible) {
        for (final id in allIds) {
          expect(
            find.byKey(Key('order_card_$id')),
            visible.contains(id) ? findsOneWidget : findsNothing,
            reason: '$id visibility',
          );
        }
      }

      expectVisible(allIds.toSet());

      await tester.tap(find.byKey(const Key('orders_filter_pending')));
      await tester.pumpAndSettle();
      expectVisible({'pending', 'empty-status'});

      await tester.tap(find.byKey(const Key('orders_filter_completed')));
      await tester.pumpAndSettle();
      expectVisible({'confirmed', 'completed', 'delivered', 'fulfilled'});

      await tester.tap(find.byKey(const Key('orders_filter_cancelled')));
      await tester.pumpAndSettle();
      expectVisible({'cancelled', 'rejected'});

      await tester.tap(find.byKey(const Key('orders_filter_all')));
      await tester.pumpAndSettle();
      expectVisible(allIds.toSet());
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('short filtered views automatically load more pages', (
    tester,
  ) async {
    final orders = <OrderRow>[
      for (var i = 0; i < 20; i++)
        _order(
          id: 'order-${i.toString().padLeft(2, '0')}',
          status: 'pending',
          totalMmk: 1000,
        ),
      for (var i = 20; i < 25; i++)
        _order(
          id: 'order-${i.toString().padLeft(2, '0')}',
          status: 'cancelled',
          totalMmk: 1000,
        ),
    ];
    final repo = await _pumpOrders(tester, orders: orders);
    expect(find.text('20 orders'), findsOneWidget);
    expect(find.byKey(const Key('order_card_order-20')), findsNothing);

    await tester.tap(find.byKey(const Key('orders_filter_cancelled')));
    await tester.pumpAndSettle();
    expect(find.text('25 orders'), findsOneWidget);
    expect(find.byKey(const Key('order_card_order-20')), findsOneWidget);
    expect(find.byKey(const Key('order_card_order-00')), findsNothing);
    expect(repo.orders, hasLength(25));
    expect(tester.takeException(), isNull);
  });

  testWidgets('cancelling a pending order moves it to the cancelled tab', (
    tester,
  ) async {
    final repo = await _pumpOrders(
      tester,
      orders: [
        _order(id: 'pending-1', totalMmk: 5000),
        _order(id: 'completed-1', status: 'completed', totalMmk: 7000),
      ],
    );
    expect(tester.takeException(), isNull);

    await tester.tap(find.byKey(const Key('orders_filter_pending')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('order_card_pending-1')), findsOneWidget);
    expect(find.byKey(const Key('order_card_completed-1')), findsNothing);

    await tester.tap(find.byKey(const Key('cancel_order_pending-1')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('confirm_cancel_order_button')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('order_card_pending-1')), findsNothing);
    expect(find.byKey(const Key('orders_filter_empty')), findsOneWidget);

    await tester.tap(find.byKey(const Key('orders_filter_cancelled')));
    await tester.pumpAndSettle();
    final card = find.byKey(const Key('order_card_pending-1'));
    expect(card, findsOneWidget);
    expect(
      find.descendant(of: card, matching: find.text('Cancelled')),
      findsOneWidget,
    );
    expect(find.byKey(const Key('cancel_order_pending-1')), findsNothing);
    expect(
      find.descendant(
        of: find.byKey(const Key('orders_summary_header')),
        matching: find.text('7,000 MMK'),
      ),
      findsOneWidget,
    );
    expect(repo.orders.first.status, 'cancelled');
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'header total excludes cancelled orders and only pending orders can cancel',
    (tester) async {
      await _pumpOrders(
        tester,
        size: const Size(360, 1400),
        orders: [
          _order(id: 'pending-online', totalMmk: 5000),
          _order(id: 'queued-offline', totalMmk: 3000, queued: true),
          _order(id: 'confirmed-1', totalMmk: 7000, status: 'confirmed'),
          _order(id: 'completed-1', totalMmk: 2000, status: 'completed'),
          _order(id: 'cancelled-1', totalMmk: 9000, status: 'cancelled'),
        ],
      );
      expect(tester.takeException(), isNull);

      final header = find.byType(FarmGlassSurface);
      expect(header, findsOneWidget);
      expect(
        find.descendant(of: header, matching: find.text('17,000 MMK')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: header, matching: find.text('5 orders')),
        findsOneWidget,
      );
      expect(find.text('17,000 MMK'), findsOneWidget);

      expect(
        find.byKey(const Key('cancel_order_pending-online')),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('cancel_order_queued-offline')),
        findsOneWidget,
      );
      expect(find.byKey(const Key('cancel_order_confirmed-1')), findsNothing);
      expect(find.byKey(const Key('cancel_order_completed-1')), findsNothing);
      expect(find.byKey(const Key('cancel_order_cancelled-1')), findsNothing);

      final cancelFinder = find.byKey(const Key('cancel_order_pending-online'));
      expect(tester.getSize(cancelFinder).height, 44);
      final button = tester.widget<OutlinedButton>(cancelFinder);
      expect(button.onPressed, isNotNull);
      expect(button.style?.shape?.resolve({}), isA<StadiumBorder>());
      expect(
        button.style?.foregroundColor?.resolve({}),
        Theme.of(tester.element(cancelFinder)).colorScheme.error,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('confirming cancellation shows busy state and updates the card', (
    tester,
  ) async {
    final repo = await _pumpOrders(
      tester,
      orders: [_order(id: 'order-1', totalMmk: 5000)],
    );
    expect(tester.takeException(), isNull);

    final cancelFinder = find.byKey(const Key('cancel_order_order-1'));
    expect(cancelFinder, findsOneWidget);
    await tester.tap(cancelFinder);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('cancel_order_dialog')), findsOneWidget);
    expect(find.text('Cancel this order?'), findsOneWidget);
    expect(
      tester.getSize(find.byKey(const Key('keep_order_button'))).height,
      44,
    );
    expect(
      tester
          .getSize(find.byKey(const Key('confirm_cancel_order_button')))
          .height,
      44,
    );

    await tester.tap(find.byKey(const Key('keep_order_button')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('cancel_order_dialog')), findsNothing);
    expect(repo.cancelCalls, isEmpty);

    final gate = Completer<void>();
    repo.cancelGate = gate;
    await tester.tap(cancelFinder);
    await tester.pumpAndSettle();
    expect(
      tester.widget<OutlinedButton>(cancelFinder).onPressed,
      isNull,
      reason: 'card action disables while its dialog is open',
    );
    await tester.tap(find.byKey(const Key('confirm_cancel_order_button')));
    await tester.pump();

    final dialog = find.byKey(const Key('cancel_order_dialog'));
    expect(dialog, findsOneWidget);
    expect(
      find.descendant(
        of: dialog,
        matching: find.byType(CircularProgressIndicator),
      ),
      findsOneWidget,
    );
    expect(
      tester
          .widget<OutlinedButton>(find.byKey(const Key('keep_order_button')))
          .onPressed,
      isNull,
    );
    expect(
      tester
          .widget<FilledButton>(
            find.byKey(const Key('confirm_cancel_order_button')),
          )
          .onPressed,
      isNull,
    );
    expect(repo.cancelCalls, ['order-1']);

    gate.complete();
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.byKey(const Key('cancel_order_dialog')), findsNothing);
    expect(find.byKey(const Key('cancel_order_order-1')), findsNothing);
    final card = find.byKey(const Key('order_card_order-1'));
    expect(
      find.descendant(of: card, matching: find.text('Cancelled')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: card, matching: find.text('5,000 MMK')),
      findsOneWidget,
    );
    final header = find.byType(FarmGlassSurface);
    expect(
      find.descendant(of: header, matching: find.text('0 MMK')),
      findsOneWidget,
    );
    expect(find.text('Order cancelled'), findsOneWidget);
    expect(repo.orders.single.status, 'cancelled');
    expect(repo.orders.single.queued, isFalse);
  });

  testWidgets('cancellation errors keep the order pending and show a message', (
    tester,
  ) async {
    final repo = await _pumpOrders(
      tester,
      orders: [_order(id: 'order-1', totalMmk: 5000)],
    );
    final cases = <(Object, String)>[
      (
        const OrderException('offline', 'Connect to the internet.'),
        'You are offline. Connect to the internet to cancel this order.',
      ),
      (
        const OrderException('not_cancellable', 'Not cancellable.'),
        'Only pending orders can be cancelled.',
      ),
      (
        const OrderException('not_owner', 'Not owner.'),
        'You can only cancel your own orders.',
      ),
      (
        const OrderException('not_found', 'Missing.'),
        'This order no longer exists.',
      ),
      (
        StateError('unexpected'),
        'Could not cancel the order. Please try again.',
      ),
    ];

    for (final (error, message) in cases) {
      repo.cancelError = error;
      await tester.tap(find.byKey(const Key('cancel_order_order-1')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('confirm_cancel_order_button')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('cancel_order_dialog')), findsOneWidget);
      final errorFinder = find.byKey(const Key('cancel_order_error'));
      expect(errorFinder, findsOneWidget);
      expect(tester.widget<Text>(errorFinder).data, message);

      await tester.tap(find.byKey(const Key('keep_order_button')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('cancel_order_dialog')), findsNothing);
      final card = find.byKey(const Key('order_card_order-1'));
      expect(
        find.descendant(of: card, matching: find.text('Pending')),
        findsOneWidget,
      );
      expect(find.byKey(const Key('cancel_order_order-1')), findsOneWidget);
      final header = find.byType(FarmGlassSurface);
      expect(
        find.descendant(of: header, matching: find.text('5,000 MMK')),
        findsOneWidget,
      );
    }
    expect(repo.cancelCalls, hasLength(cases.length));
    expect(repo.orders.single.status, 'pending');
    expect(tester.takeException(), isNull);
  });
}

import 'dart:convert';
import 'dart:typed_data';

import 'package:appwrite/models.dart' as models;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:taung_thu_meit_swe/core/i18n/locale_controller.dart';
import 'package:taung_thu_meit_swe/core/theme/app_theme.dart';
import 'package:taung_thu_meit_swe/core/widgets/farm_ui_kit.dart';
import 'package:taung_thu_meit_swe/features/market/market_repository.dart';
import 'package:taung_thu_meit_swe/features/market/market_screen.dart';
import 'package:taung_thu_meit_swe/l10n/app_localizations.dart';

final Uint8List _transparentPng = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNkYAAAAAYAAjCB0C8AAAAASUVORK5CYII=',
);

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

List<models.Row> _rows(int count, {bool myanmar = false}) {
  return [
    for (var i = 0; i < count; i++)
      models.Row.fromMap({
        r'$id': 'listing-$i',
        r'$sequence': 'listing-$i',
        r'$tableId': 'produce_listings',
        r'$databaseId': 'agrilink',
        r'$createdAt': '2026-12-24T10:00:00.000Z',
        r'$updatedAt': '2026-12-24T10:00:00.000Z',
        r'$permissions': const <String>[],
        'data': {
          'product': myanmar ? 'စပါးသီးနှံ ${i + 1}' : 'Paddy rice ${i + 1}',
          'condition': 'dry',
          'price_mmk': 1200 + i,
          'quantity_viss': 5,
          'photo_id': 'listing-$i',
          'seller_name': myanmar ? 'ကိုအောင်' : 'Ko Aung',
          'contact': '0912345678',
          'township': 'Taungoo',
        },
      }),
  ];
}

Future<void> _pumpMarket(
  WidgetTester tester, {
  required Size size,
  required String locale,
  required List<models.Row> rows,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await tester.binding.setSurfaceSize(size);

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

  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        marketProvider.overrideWithValue(_FakeMarket(rows)),
      ],
      child: MaterialApp(
        locale: Locale(locale),
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        theme: AppTheme.light(languageCode: locale),
        home: const Scaffold(body: MarketScreen(topInset: 68, bottomInset: 96)),
      ),
    ),
  );
  await tester.pumpAndSettle();
  expect(find.byType(MarketBanner), findsOneWidget);
  expect(tester.takeException(), isNull);
}

double _scrollOffset(WidgetTester tester) {
  final scrollable = tester.state<ScrollableState>(
    find.descendant(
      of: find.byType(ListView),
      matching: find.byType(Scrollable),
    ),
  );
  return scrollable.position.pixels;
}

void main() {
  testWidgets(
    'phone shows one compact harvest pill sticky above the bottom nav',
    (tester) async {
      await _pumpMarket(
        tester,
        size: const Size(360, 800),
        locale: 'en',
        rows: _rows(12),
      );

      final bannerFinder = find.byType(MarketBanner);
      final banner = tester.widget<MarketBanner>(bannerFinder);
      expect(banner.sell, isTrue);
      expect(find.byKey(const Key('market_harvest_pill')), findsOneWidget);
      expect(find.text('Sell your harvest'), findsOneWidget);

      final rect = tester.getRect(bannerFinder);
      expect(rect.right, closeTo(360 - 16, 0.1));
      // bottomInset(96) + 8 keeps the pill clear of a 96px bottom nav.
      expect(rect.bottom, closeTo(800 - 96 - 8, 0.1));
      expect(rect.left, greaterThanOrEqualTo(0));
      expect(rect.width, lessThanOrEqualTo(168));
      // The widget keeps a 44dp touch target around the compact visual pill.
      expect(rect.height, closeTo(44, 0.1));
      final pill = tester.getRect(find.byKey(const Key('market_harvest_pill')));
      expect(pill.width, lessThanOrEqualTo(168));
      expect(pill.height, closeTo(34, 0.1));
      expect(pill.right, closeTo(rect.right, 0.1));
      expect(pill.bottom, closeTo(rect.bottom - 5, 0.1));

      // The overlay stays fixed while the feed underneath scrolls.
      await tester.drag(find.byType(ListView), const Offset(0, -700));
      await tester.pumpAndSettle();
      expect(_scrollOffset(tester), greaterThan(100));
      expect(find.byType(MarketBanner), findsOneWidget);
      expect(tester.getRect(find.byType(MarketBanner)), rect);

      await tester.tap(bannerFinder);
      await tester.pumpAndSettle();
      expect(find.byType(SellScreen), findsOneWidget);
      expect(find.text('Sell your harvest'), findsWidgets);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('market feed uses matte cards and bounded photo decode', (
    tester,
  ) async {
    await _pumpMarket(
      tester,
      size: const Size(360, 800),
      locale: 'en',
      rows: _rows(6),
    );

    final list = tester.widget<ListView>(find.byType(ListView).first);
    expect(list.scrollCacheExtent, const ScrollCacheExtent.pixels(600));
    expect(
      (list.childrenDelegate as SliverChildBuilderDelegate)
          .addAutomaticKeepAlives,
      isFalse,
    );

    final cardFinder = find.byType(MarketListingCard).first;
    final card = tester.widget<FarmCard>(
      find.descendant(of: cardFinder, matching: find.byType(FarmCard)),
    );
    expect(card.blur, 0);
    expect(card.glow, isFalse);

    final image = tester.widget<Image>(
      find.descendant(of: cardFinder, matching: find.byType(Image)),
    );
    final resized = image.image as ResizeImage;
    expect(
      resized.width,
      (tester.getSize(cardFinder).width * tester.view.devicePixelRatio).round(),
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('phone harvest pill fits Myanmar copy at 360px', (tester) async {
    await _pumpMarket(
      tester,
      size: const Size(360, 800),
      locale: 'my',
      rows: _rows(6, myanmar: true),
    );

    expect(find.byType(MarketBanner), findsOneWidget);
    expect(find.text('သီးနှံရောင်းမည်'), findsOneWidget);
    final rect = tester.getRect(find.byType(MarketBanner));
    expect(rect.left, greaterThanOrEqualTo(0));
    expect(rect.right, closeTo(360 - 16, 0.1));
    expect(rect.width, lessThanOrEqualTo(168));
    expect(rect.height, closeTo(44, 0.1));
    final pill = tester.getRect(find.byKey(const Key('market_harvest_pill')));
    expect(pill.width, lessThanOrEqualTo(168));
    expect(pill.height, closeTo(34, 0.1));
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'wide layout pins one harvest panel and pads the feed clear of it',
    (tester) async {
      await _pumpMarket(
        tester,
        size: const Size(1024, 800),
        locale: 'en',
        rows: _rows(12),
      );

      final bannerFinder = find.byType(MarketBanner);
      final banner = tester.widget<MarketBanner>(bannerFinder);
      expect(banner.sell, isTrue);
      expect(find.text('Sell your harvest'), findsOneWidget);

      final rect = tester.getRect(bannerFinder);
      expect(rect.width, lessThanOrEqualTo(168));
      expect(rect.height, closeTo(44, 0.1));
      expect(rect.right, closeTo(1024 - 16, 0.1));
      expect(rect.top, closeTo(68 + 16, 0.1));
      final pill = tester.getRect(find.byKey(const Key('market_harvest_pill')));
      expect(pill.width, lessThanOrEqualTo(168));
      expect(pill.height, closeTo(34, 0.1));

      final list = tester.widget<ListView>(find.byType(ListView));
      final padding = list.padding! as EdgeInsets;
      expect(padding.left, 16);
      expect(padding.top, 16 + 68);
      expect(padding.right, 16 + 168 + 16);
      expect(padding.bottom, 32 + 96);

      // Visible listing content ends before the overlay panel starts.
      final firstCard = tester.getRect(find.byType(MarketListingCard).first);
      expect(firstCard.right, lessThanOrEqualTo(rect.left));

      await tester.drag(find.byType(ListView), const Offset(0, -900));
      await tester.pumpAndSettle();
      expect(_scrollOffset(tester), greaterThan(100));
      expect(find.byType(MarketBanner), findsOneWidget);
      expect(tester.getRect(find.byType(MarketBanner)), rect);

      await tester.tap(bannerFinder);
      await tester.pumpAndSettle();
      expect(find.byType(SellScreen), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
}

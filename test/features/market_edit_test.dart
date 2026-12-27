import 'dart:typed_data';

import 'package:appwrite/models.dart' as models;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:taung_thu_meit_swe/core/i18n/locale_controller.dart';
import 'package:taung_thu_meit_swe/features/market/market_repository.dart';
import 'package:taung_thu_meit_swe/features/market/market_screen.dart';

class _Market implements MarketRepository {
  Map<String, dynamic>? saved;
  String? editedId;
  final posts = <models.Row>[];
  @override
  Future<List<models.Row>> list() async => posts;
  @override
  bool owns(models.Row row) => row.$permissions.contains('delete("user:me")');
  @override
  Future<Uint8List> photo(String id) async => throw StateError('No preview');
  @override
  Future<void> save(
    Uint8List? bytes,
    String extension,
    Map<String, dynamic> data, {
    models.Row? existing,
  }) async {
    expect(bytes, isNull);
    saved = data;
    editedId = existing?.$id;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  testWidgets(
    'My posts shows only owned listings, even with identical seller details',
    (tester) async {
      final market = _Market();
      for (final owner in ['other', 'me']) {
        market.posts.add(
          models.Row.fromMap({
            r'$id': owner,
            r'$permissions': ['delete("user:$owner")'],
            'seller_name': 'Same name',
            'contact': '09123456789',
            'condition': 'wet',
            'price_mmk': 100,
            'quantity_viss': 5,
            'product': owner == 'me' ? 'My rice' : 'Other rice',
          }),
        );
      }
      await tester.pumpWidget(
        ProviderScope(
          overrides: [marketProvider.overrideWithValue(market)],
          child: const MaterialApp(
            home: Scaffold(body: MarketScreen(onlyMine: true)),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('My rice'), findsOneWidget);
      expect(find.text('Other rice'), findsNothing);
      expect(find.text('Your listings (1)'), findsOneWidget);
      expect(find.byTooltip('Edit listing'), findsOneWidget);
      expect(find.byTooltip('Remove listing'), findsOneWidget);
      market.posts.removeLast();
      await tester.drag(find.byType(ListView), const Offset(0, 400));
      await tester.pumpAndSettle();
      expect(find.textContaining('haven’t posted'), findsOneWidget);
      expect(find.text('Other rice'), findsNothing);
    },
  );
  testWidgets('Pending local listing shows the pending sync pill', (
    tester,
  ) async {
    final market = _Market();
    final row = models.Row.fromMap({
      r'$id': 'pending-1',
      r'$sequence': 'pending-1',
      r'$tableId': 'produce_listings',
      r'$databaseId': 'agrilink',
      r'$createdAt': '2026-12-24T10:00:00.000Z',
      r'$updatedAt': '2026-12-24T10:00:00.000Z',
      r'$permissions': ['delete("user:me")'],
      'data': {
        'product': 'Offline rice',
        'condition': 'dry',
        'price_mmk': 1200,
        'quantity_viss': 5,
        'photo_id': 'pending-1',
        'seller_name': 'Me',
        'phone': '0912345678',
        'contact': '0912345678',
        '_pending': true,
      },
    });
    await tester.pumpWidget(
      ProviderScope(
        overrides: [marketProvider.overrideWithValue(market)],
        child: MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: MarketListingCard(row: row, onChanged: () {}),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Offline rice'), findsOneWidget);
    expect(find.text('Your post'), findsOneWidget);
    expect(find.text('Pending sync'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'Edit keeps the listing and photo, supports a new price and requires seller name',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(420, 1500));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final market = _Market();
      final row = models.Row.fromMap({
        r'$id': 'old',
        'product': 'Rice',
        'condition': 'dry',
        'quantity_viss': 30,
        'price_mmk': 24000,
        'price_unit': 'tin',
        'stock_unit': 'tin',
        'town_id': 'pyay',
        'contact': '09123456789',
      });
      expect(listingPhoto(row), 'old');
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sharedPreferencesProvider.overrideWithValue(prefs),
            marketProvider.overrideWithValue(market),
          ],
          child: MaterialApp(home: SellScreen(existing: row)),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Rice'), findsOneWidget);
      expect(find.text('2'), findsOneWidget);
      expect(find.textContaining('Pyay'), findsOneWidget);
      await tester.tap(find.text('Save changes'));
      await tester.pumpAndSettle();
      expect(find.text('Enter your name'), findsOneWidget);
      await tester.enterText(find.byType(TextField).at(3), 'Farmer');
      await tester.enterText(find.byType(TextField).at(1), '25000');
      await tester.tap(find.text('Wet'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Save changes'));
      await tester.pump();
      expect(market.editedId, 'old');
      expect(market.saved?['price_mmk'], 25000);
      expect(market.saved?['seller_name'], 'Farmer');
      expect(market.saved?['condition'], 'wet');
      expect(market.saved?['quantity_viss'], 30);
      expect(market.saved?['town_id'], 'pyay');
    },
  );
}

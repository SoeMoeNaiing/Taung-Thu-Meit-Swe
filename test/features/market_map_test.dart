import 'dart:convert';
import 'dart:typed_data';

import 'package:appwrite/models.dart' as models;
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taung_thu_meit_swe/core/theme/app_theme.dart';
import 'package:taung_thu_meit_swe/core/widgets/farm_ui_kit.dart';
import 'package:taung_thu_meit_swe/features/market/market_map_screen.dart';
import 'package:taung_thu_meit_swe/features/market/market_repository.dart';
import 'package:taung_thu_meit_swe/features/market/market_screen.dart';
import 'package:taung_thu_meit_swe/features/market/seller_location.dart';

final Uint8List _transparentPng = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNkYAAAAAYAAjCB0C8AAAAASUVORK5CYII=',
);

class _MemoryTileProvider extends TileProvider {
  @override
  ImageProvider getImage(TileCoordinates coordinates, TileLayer options) =>
      MemoryImage(_transparentPng);
}

class _BrokenTileProvider extends TileProvider {
  @override
  ImageProvider getImage(TileCoordinates coordinates, TileLayer options) =>
      MemoryImage(Uint8List.fromList([1, 2, 3, 4]));
}

class _Market implements MarketRepository {
  @override
  bool owns(models.Row row) => false;
  @override
  Future<Uint8List> photo(String id) async => throw StateError('No preview');
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  test('listingCoordinates validates uploader GPS fields', () {
    expect(
      listingCoordinates({'latitude': 18.94, 'longitude': 96.44}),
      isNotNull,
    );
    expect(
      listingCoordinates({'latitude': 18.94, 'longitude': 96.44})!.latitude,
      18.94,
    );
    expect(listingCoordinates({'town_id': 'pyay'}), isNull);
    expect(
      listingCoordinates({'latitude': '18.94', 'longitude': 96.44}),
      isNull,
    );
    expect(listingCoordinates({'latitude': 91.0, 'longitude': 96.44}), isNull);
    expect(listingCoordinates({'latitude': 18.94, 'longitude': 181.0}), isNull);
    expect(
      listingCoordinates({'latitude': double.nan, 'longitude': 96.44}),
      isNull,
    );
  });

  testWidgets('map screen shows FlutterMap marker and uploader coordinates', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(390, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: MarketMapScreen(
          latitude: 18.94,
          longitude: 96.44,
          title: 'Rice',
          tileProvider: _MemoryTileProvider(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.byKey(const Key('market_map_screen')), findsOneWidget);
    expect(find.byType(FlutterMap), findsOneWidget);
    expect(find.byKey(const ValueKey('market_map_marker')), findsOneWidget);
    expect(
      find.byKey(const ValueKey('market_map_coordinates')),
      findsOneWidget,
    );
    expect(find.text('18.94, 96.44'), findsOneWidget);
    expect(find.text('Rice'), findsOneWidget);
    expect(find.text('Seller’s approximate location'), findsOneWidget);
    expect(find.text('© OpenStreetMap contributors'), findsOneWidget);
    expect(find.byTooltip('Recenter on seller location'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('market_map_offline_notice')),
      findsNothing,
    );
    expect(
      find.byKey(const ValueKey('market_map_origin_marker')),
      findsNothing,
    );
    expect(
      find.byKey(const ValueKey('market_map_route_polyline')),
      findsNothing,
    );
    expect(find.byKey(const ValueKey('market_map_distance')), findsNothing);

    await tester.tap(find.byKey(const ValueKey('market_map_recenter')));
    await tester.pump();
    expect(tester.takeException(), isNull);
  });

  testWidgets('map screen with farm origin draws route and distance', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(360, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: MarketMapScreen(
          latitude: 21.9588,
          longitude: 96.0891,
          title: 'Mandalay Agro',
          originLatitude: 18.942134,
          originLongitude: 96.4378,
          tileProvider: _MemoryTileProvider(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('Shop location'), findsOneWidget);
    expect(find.text('Mandalay Agro'), findsOneWidget);
    expect(find.text('Shop’s saved location'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('market_map_origin_marker')),
      findsOneWidget,
    );
    expect(find.byKey(const ValueKey('market_map_marker')), findsOneWidget);
    final polylineLayer = tester.widget(
      find.byKey(const ValueKey('market_map_route_polyline')),
    ) as PolylineLayer;
    expect(polylineLayer.polylines, hasLength(1));
    expect(polylineLayer.polylines.single.points, hasLength(2));
    expect(polylineLayer.polylines.single.points.first.latitude, 18.942134);
    expect(polylineLayer.polylines.single.points.last.latitude, 21.9588);
    final distance = find.byKey(const ValueKey('market_map_distance'));
    expect(distance, findsOneWidget);
    expect(find.textContaining('km from your farm'), findsOneWidget);
    expect(find.byTooltip('Recenter on shop and farm'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('market_map_recenter')));
    await tester.pump();
    expect(tester.takeException(), isNull);
  });

  testWidgets('map screen renders cleanly in dark mode at 360px', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(360, 720));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark(),
        home: MarketMapScreen(
          latitude: 21.9162,
          longitude: 95.956,
          title: 'မြေပဲ သီးနှံ',
          tileProvider: _MemoryTileProvider(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('21.92, 95.96'), findsOneWidget);
    expect(find.text('မြေပဲ သီးနှံ'), findsOneWidget);
    expect(find.byKey(const ValueKey('market_map_marker')), findsOneWidget);
  });

  testWidgets(
    'map screen keeps marker and shows offline notice when tiles fail',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(390, 800));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(),
          home: MarketMapScreen(
            latitude: 18.94,
            longitude: 96.44,
            tileProvider: _BrokenTileProvider(),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.byKey(const ValueKey('market_map_marker')), findsOneWidget);
      expect(find.text('18.94, 96.44'), findsOneWidget);
      expect(
        find.byKey(const ValueKey('market_map_offline_notice')),
        findsOneWidget,
      );
      expect(find.textContaining('Map needs internet'), findsOneWidget);
    },
  );

  testWidgets('listing card with coordinates opens the in-app map', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(390, 1200));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final row = models.Row.fromMap({
      r'$id': 'listing-1',
      r'$sequence': 'listing-1',
      r'$tableId': 'produce_listings',
      r'$databaseId': 'agrilink',
      r'$createdAt': '2026-12-24T10:00:00.000Z',
      r'$updatedAt': '2026-12-24T10:00:00.000Z',
      r'$permissions': const <String>[],
      'data': {
        'product': 'Sesame',
        'condition': 'dry',
        'price_mmk': 1200,
        'quantity_viss': 5,
        'photo_id': 'listing-1',
        'seller_name': 'Ko Aung',
        'contact': '0912345678',
        'latitude': 18.94,
        'longitude': 96.44,
      },
    });

    await tester.pumpWidget(
      ProviderScope(
        overrides: [marketProvider.overrideWithValue(_Market())],
        child: MaterialApp(
          theme: AppTheme.light(),
          home: Scaffold(
            body: SingleChildScrollView(
              child: MarketListingCard(
                row: row,
                onChanged: () {},
                mapBuilder: (_, lat, lng, title) => MarketMapScreen(
                  latitude: lat,
                  longitude: lng,
                  title: title,
                  tileProvider: _MemoryTileProvider(),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Approx. GPS · 18.94, 96.44'), findsOneWidget);
    final mapButton = find.byKey(const ValueKey('listing_map_listing-1'));
    expect(mapButton, findsOneWidget);
    expect(find.text('View on map'), findsOneWidget);

    await tester.ensureVisible(mapButton);
    await tester.tap(mapButton);
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('market_map_screen')), findsOneWidget);
    expect(find.byType(FlutterMap), findsOneWidget);
    expect(
      find.byKey(const ValueKey('market_map_coordinates')),
      findsOneWidget,
    );
    expect(find.text('18.94, 96.44'), findsOneWidget);
    expect(find.byType(FarmBackButton), findsOneWidget);
    await tester.tap(find.byType(FarmBackButton));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('market_map_screen')), findsNothing);
    expect(find.text('View on map'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('listing card without coordinates hides the map button', (
    tester,
  ) async {
    final row = models.Row.fromMap({
      r'$id': 'listing-2',
      r'$sequence': 'listing-2',
      r'$tableId': 'produce_listings',
      r'$databaseId': 'agrilink',
      r'$createdAt': '2026-12-24T10:00:00.000Z',
      r'$updatedAt': '2026-12-24T10:00:00.000Z',
      r'$permissions': const <String>[],
      'data': {
        'product': 'Peanut',
        'condition': 'dry',
        'price_mmk': 1200,
        'quantity_viss': 5,
        'photo_id': 'listing-2',
        'contact': '0912345678',
        'town_id': 'pyay',
      },
    });

    await tester.pumpWidget(
      ProviderScope(
        overrides: [marketProvider.overrideWithValue(_Market())],
        child: MaterialApp(
          theme: AppTheme.light(),
          home: Scaffold(
            body: SingleChildScrollView(
              child: MarketListingCard(row: row, onChanged: () {}),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.textContaining('Pyay'), findsOneWidget);
    expect(find.byKey(const ValueKey('listing_map_listing-2')), findsNothing);
  });
}

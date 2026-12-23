import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:taung_thu_meit_swe/features/market/market_repository.dart';
import 'package:taung_thu_meit_swe/features/market/market_screen.dart';

import 'package:shared_preferences/shared_preferences.dart';
import 'package:taung_thu_meit_swe/core/i18n/locale_controller.dart';
import 'package:taung_thu_meit_swe/core/services/location/location_provider.dart';
import 'package:taung_thu_meit_swe/features/market/seller_location.dart';

void main() {
  test(
    'Only saved locations are posted and old rows have no invented location',
    () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final scope = ProviderContainer(
        overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
      );
      addTearDown(scope.dispose);
      Map<String, dynamic> location() =>
          listingLocation(scope.read(farmLocationControllerProvider));
      expect(location(), isEmpty);
      expect(locationLabel({}, myanmar: false), isNull);
      final controller = scope.read(farmLocationControllerProvider.notifier);
      await controller.useGpsCoordinates(lat: 18.942134, lng: 96.4378);
      expect(location(), {'latitude': 18.94, 'longitude': 96.44});
      await controller.selectRegionAndTown(regionId: 'bago', townId: 'pyay');
      expect(location(), {'town_id': 'pyay'});
      expect(locationLabel(location(), myanmar: true), contains('ပြည်'));
    },
  );
  test('Stock supports Myanmar decimals and 15 viss per tin', () {
    expect(stock('၂.၅', Unit.tin), 37.5);
    expect(stock('15', Unit.viss), 15);
    expect(weights(30), '30 ပိဿာ  ≈  2 တင်း');
    expect(price('၃၀၀၀'), 3000);
    for (final invalid in ['0', '-3', 'NaN', '0.0001', '1e2', '']) {
      expect(stock(invalid, Unit.viss), isNull);
      expect(price(invalid), isNull);
    }
  });
  testWidgets('Farmer can set a mixed-unit price and must add a photo', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(390, 1100));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    SharedPreferences.setMockInitialValues({
      'farm_location_onboarding_done_v1': true,
      'farm_location_is_gps_v1': true,
      'farm_location_lat_v1': 18.942134,
      'farm_location_lng_v1': 96.4378,
    });
    final prefs = await SharedPreferences.getInstance();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
        child: const MaterialApp(home: SellScreen()),
      ),
    );
    expect(find.text('Seller name *'), findsOneWidget);
    expect(find.textContaining('18.94, 96.44'), findsOneWidget);
    await tester.tap(find.text('Dry'));
    await tester.enterText(find.byType(TextField).at(1), '2000');
    await tester.tap(find.text('တင်း').last);
    await tester.enterText(find.byType(TextField).at(2), '၂');
    await tester.pumpAndSettle();
    expect(find.textContaining('60000'), findsOneWidget);
    await tester.ensureVisible(find.text('Publish listing'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Publish listing'));
    await tester.pump();
    expect(find.text('Add a product photo'), findsOneWidget);
  });
}

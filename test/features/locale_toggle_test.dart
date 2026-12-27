import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:taung_thu_meit_swe/app.dart';
import 'package:taung_thu_meit_swe/core/i18n/locale_controller.dart';
import 'package:taung_thu_meit_swe/core/services/sync/sync_provider.dart';

void main() {
  testWidgets('toggles between Burmese (my) and English (en)', (tester) async {
    SharedPreferences.setMockInitialValues({'app_locale_code': 'my'});
    final prefs = await SharedPreferences.getInstance();

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          farmerCloudBootstrapProvider.overrideWith((ref) async {}),
        ],
        child: const TaungThuMeitSweApp(),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('home_app_title')), findsOneWidget);
    expect(find.text('Taung Thu Mate Swe'), findsOneWidget);
    expect(find.text('စိုက်ခင်းတည်နေရာ ရွေးချယ်ရန်'), findsOneWidget);

    await tester.tap(find.byKey(const Key('locale_toggle_button')));
    await tester.pumpAndSettle();

    expect(find.text('Taung Thu Mate Swe'), findsOneWidget);
    expect(find.text('Set your farm location'), findsOneWidget);
  });
}

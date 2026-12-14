import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:taung_thu_meit_swe/app.dart';
import 'package:taung_thu_meit_swe/core/i18n/locale_controller.dart';

void main() {
  testWidgets('App boots cleanly into home screen', (tester) async {
    SharedPreferences.setMockInitialValues({'app_locale_code': 'en'});
    final prefs = await SharedPreferences.getInstance();

    await tester.pumpWidget(
      ProviderScope(
        overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
        child: const TaungThuMeitSweApp(),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Taung Thu Meit Swe'), findsWidgets);
  });
}

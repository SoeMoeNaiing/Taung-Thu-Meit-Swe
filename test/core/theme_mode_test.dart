import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:taung_thu_meit_swe/core/theme/app_theme.dart';
import 'package:taung_thu_meit_swe/core/theme/theme_controller.dart';

double _contrast(Color a, Color b) {
  final la = a.computeLuminance();
  final lb = b.computeLuminance();
  final hi = la > lb ? la : lb;
  final lo = la > lb ? lb : la;
  return (hi + 0.05) / (lo + 0.05);
}

void main() {
  test('dark palette keeps readable contrast and hero tokens', () {
    const light = AppColors.light;
    const dark = AppColors.dark;

    expect(dark.bgPage.computeLuminance(), lessThan(0.05));
    expect(dark.bgSurface.computeLuminance(), lessThan(0.08));
    expect(_contrast(dark.textMain, dark.bgSurface), greaterThan(7));
    expect(_contrast(dark.textMuted, dark.bgSurface), greaterThan(4.5));
    expect(_contrast(dark.brandPrimary, dark.bgSurface), greaterThan(4.5));
    expect(_contrast(dark.heroStart, dark.onHero), greaterThan(7));
    expect(_contrast(dark.heroEnd, dark.onHero), greaterThan(4.5));
    expect(light.heroStart, isNot(dark.heroStart));

    final lerped = light.lerp(dark, 0.5);
    expect(lerped.heroStart, isNot(light.heroStart));
    expect(lerped.onHero, isNotNull);
  });

  test('dark theme exposes onPrimary that contrasts with brandPrimary', () {
    final light = AppTheme.light(languageCode: 'en');
    final dark = AppTheme.dark(languageCode: 'my');

    expect(light.brightness, Brightness.light);
    expect(dark.brightness, Brightness.dark);
    expect(
      _contrast(dark.colorScheme.onPrimary, dark.colorScheme.primary),
      greaterThan(4.5),
    );
    expect(light.colorScheme.onPrimary, Colors.white);
    expect(dark.filledButtonTheme.style!.minimumSize!.resolve({})!.height, 54);
  });

  test(
    'theme mode controller defaults to system and persists choices',
    () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final controller = ThemeModeController(prefs);
      expect(controller.state, ThemeMode.system);

      await controller.toggleDark(true);
      expect(controller.state, ThemeMode.dark);
      expect(prefs.getString(ThemeModeController.prefKey), 'dark');

      await controller.setMode(ThemeMode.light);
      expect(controller.state, ThemeMode.light);
      expect(prefs.getString(ThemeModeController.prefKey), 'light');

      final restored = ThemeModeController(prefs);
      expect(restored.state, ThemeMode.light);
      controller.dispose();
      restored.dispose();
    },
  );
}

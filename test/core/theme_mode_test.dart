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
  test('light palette uses pale green fills with readable contrast', () {
    const light = AppColors.light;
    const dark = AppColors.dark;

    expect(light.bgSurface.computeLuminance(), greaterThan(0.9));
    expect(light.brandPrimary.computeLuminance(), greaterThan(0.5));
    expect(_contrast(light.brandPrimary, light.onBrand), greaterThan(7));
    expect(_contrast(light.brandStrong, light.bgSurface), greaterThan(4.5));
    expect(_contrast(light.textMain, light.bgSurface), greaterThan(7));
    expect(_contrast(light.textMuted, light.bgSurface), greaterThan(4.5));

    // Light heroes are pale green with dark ink; dark heroes stay deep.
    expect(light.heroStart.computeLuminance(), greaterThan(0.5));
    expect(light.heroEnd.computeLuminance(), greaterThan(0.5));
    expect(_contrast(light.heroStart, light.onHero), greaterThan(7));
    expect(_contrast(light.heroEnd, light.onHero), greaterThan(4.5));
    expect(light.heroStart, isNot(dark.heroStart));
    expect(light.heroEnd, isNot(dark.heroEnd));

    final lerped = light.lerp(dark, 0.5);
    expect(lerped.heroStart, isNot(light.heroStart));
    expect(lerped.onHero, isNotNull);
  });

  test('dark palette keeps readable contrast and hero tokens', () {
    const light = AppColors.light;
    const dark = AppColors.dark;

    expect(dark.bgPage.computeLuminance(), lessThan(0.05));
    expect(dark.bgSurface.computeLuminance(), lessThan(0.08));
    expect(_contrast(dark.textMain, dark.bgSurface), greaterThan(7));
    expect(_contrast(dark.textMuted, dark.bgSurface), greaterThan(4.5));
    expect(_contrast(dark.brandPrimary, dark.bgSurface), greaterThan(4.5));
    expect(_contrast(dark.brandPrimary, dark.onBrand), greaterThan(7));
    expect(_contrast(dark.brandStrong, dark.bgSurface), greaterThan(4.5));
    expect(_contrast(dark.heroStart, dark.onHero), greaterThan(7));
    expect(_contrast(dark.heroEnd, dark.onHero), greaterThan(4.5));
    expect(light.heroStart, isNot(dark.heroStart));
  });

  test('themes use readable primary actions and SnackBar actions', () {
    final light = AppTheme.light(languageCode: 'en');
    final dark = AppTheme.dark(languageCode: 'my');

    expect(light.brightness, Brightness.light);
    expect(dark.brightness, Brightness.dark);
    expect(light.colorScheme.primary, AppColors.light.brandStrong);
    expect(dark.colorScheme.primary, AppColors.dark.brandStrong);
    expect(
      _contrast(light.colorScheme.onPrimary, light.colorScheme.primary),
      greaterThan(4.5),
    );
    expect(
      _contrast(dark.colorScheme.onPrimary, dark.colorScheme.primary),
      greaterThan(4.5),
    );
    expect(light.colorScheme.onPrimary, Colors.white);
    expect(dark.filledButtonTheme.style!.minimumSize!.resolve({})!.height, 54);

    final lightButton = light.filledButtonTheme.style!;
    expect(
      lightButton.backgroundColor!.resolve({}),
      AppColors.light.brandPrimary,
    );
    expect(lightButton.foregroundColor!.resolve({}), AppColors.light.onBrand);
    expect(
      _contrast(
        lightButton.foregroundColor!.resolve({})!,
        lightButton.backgroundColor!.resolve({})!,
      ),
      greaterThan(7),
    );

    for (final (theme, colors) in [
      (light, AppColors.light),
      (dark, AppColors.dark),
    ]) {
      final snack = theme.snackBarTheme;
      expect(snack.actionTextColor, colors.brandPrimary);
      expect(snack.backgroundColor, isNotNull);
      expect(
        _contrast(snack.actionTextColor!, snack.backgroundColor!),
        greaterThan(4.5),
      );
    }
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

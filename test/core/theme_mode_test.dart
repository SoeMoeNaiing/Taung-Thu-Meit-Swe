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
  test('light palette uses matte medium green with readable contrast', () {
    const light = AppColors.light;
    const dark = AppColors.dark;

    expect(light.bgSurface.computeLuminance(), greaterThan(0.9));
    // Medium green: noticeably deeper than the old pale mint, but not dark.
    final primaryLum = light.brandPrimary.computeLuminance();
    expect(primaryLum, greaterThan(0.10));
    expect(primaryLum, lessThan(0.30));
    expect(light.brandPrimary, const Color(0xFF2F7D5B));
    expect(light.onBrand, Colors.white);
    expect(_contrast(light.brandPrimary, light.onBrand), greaterThan(4.5));
    expect(_contrast(light.brandStrong, light.bgSurface), greaterThan(4.5));
    expect(_contrast(light.textMain, light.bgSurface), greaterThan(7));
    expect(_contrast(light.textMuted, light.bgSurface), greaterThan(4.5));
    expect(
      _contrast(light.accentHarvest, light.accentHarvestTint),
      greaterThan(4.5),
    );
    expect(_contrast(light.accentInfo, light.accentInfoTint), greaterThan(4.5));
    expect(_contrast(light.notificationRed, Colors.white), greaterThan(4.5));

    // Light heroes use the same matte medium green with white ink.
    expect(light.heroStart.computeLuminance(), greaterThan(0.1));
    expect(light.heroStart.computeLuminance(), lessThan(0.3));
    expect(light.heroEnd.computeLuminance(), greaterThan(0.1));
    expect(light.heroEnd.computeLuminance(), lessThan(0.3));
    expect(light.onHero, Colors.white);
    expect(_contrast(light.heroStart, light.onHero), greaterThan(4.5));
    expect(_contrast(light.heroEnd, light.onHero), greaterThan(4.5));
    expect(light.heroStart, isNot(dark.heroStart));
    expect(light.heroEnd, isNot(dark.heroEnd));

    final lerped = light.lerp(dark, 0.5);
    expect(lerped.heroStart, isNot(light.heroStart));
    expect(lerped.onHero, isNotNull);
  });

  test('dark palette stays calm with readable contrast and muted glass', () {
    const light = AppColors.light;
    const dark = AppColors.dark;

    expect(dark.bgPage.computeLuminance(), lessThan(0.02));
    expect(dark.bgSurface.computeLuminance(), lessThan(0.02));
    // Muted sage accents avoid bright mint glare on dark surfaces.
    expect(dark.brandPrimary.computeLuminance(), greaterThan(0.15));
    expect(dark.brandPrimary.computeLuminance(), lessThan(0.35));
    expect(dark.brandStrong.computeLuminance(), lessThan(0.35));
    expect(_contrast(dark.textMain, dark.bgSurface), greaterThan(7));
    expect(_contrast(dark.textMuted, dark.bgSurface), greaterThan(4.5));
    expect(_contrast(dark.brandPrimary, dark.bgSurface), greaterThan(4.5));
    expect(_contrast(dark.brandPrimary, dark.onBrand), greaterThan(4.5));
    expect(_contrast(dark.brandStrong, dark.bgSurface), greaterThan(4.5));
    expect(
      _contrast(dark.accentHarvest, dark.accentHarvestTint),
      greaterThan(4.5),
    );
    expect(_contrast(dark.accentInfo, dark.accentInfoTint), greaterThan(4.5));
    expect(_contrast(dark.notificationRed, Colors.white), greaterThan(4.5));
    expect(_contrast(dark.heroStart, dark.onHero), greaterThan(4.5));
    expect(_contrast(dark.heroEnd, dark.onHero), greaterThan(4.5));
    expect(dark.heroStart.computeLuminance(), lessThan(0.1));
    expect(dark.heroEnd.computeLuminance(), lessThan(0.1));
    expect(light.heroStart, isNot(dark.heroStart));

    // Glass is deliberately translucent so the paddy backdrop shows through,
    // while dark mode keeps a quieter highlight than light mode.
    expect(light.glassSurface.a, greaterThan(0.65));
    expect(light.glassSurface.a, lessThan(0.85));
    expect(dark.glassSurface.a, greaterThan(0.65));
    expect(dark.glassSurface.a, lessThan(0.85));
    expect(light.glassHighlight.a, greaterThan(0.25));
    expect(light.glassHighlight.a, lessThan(0.5));
    expect(dark.glassHighlight.a, greaterThan(0.1));
    expect(dark.glassHighlight.a, lessThan(0.25));
    expect(light.backgroundScrim.a, greaterThan(0.55));
    expect(light.backgroundScrim.a, lessThan(0.75));
    expect(dark.backgroundScrim.a, greaterThan(0.6));
    expect(dark.backgroundScrim.a, lessThan(0.8));
    // Subtle glow stays low-alpha in both themes.
    expect(light.glassGlow.a, greaterThan(0));
    expect(light.glassGlow.a, lessThan(0.25));
    expect(dark.glassGlow.a, greaterThan(0));
    expect(dark.glassGlow.a, lessThan(0.3));
    expect(light.ambientGlowPrimary.a, lessThan(0.2));
    expect(dark.ambientGlowPrimary.a, lessThan(0.25));
  });

  test('themes use readable actions, flat AppBars and SnackBars', () {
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
      greaterThan(4.5),
    );

    for (final (theme, colors, snackAction) in [
      (light, AppColors.light, AppColors.light.brandTint),
      (dark, AppColors.dark, AppColors.dark.brandPrimary),
    ]) {
      final appBar = theme.appBarTheme;
      expect(appBar.backgroundColor, colors.bgPage);
      expect(appBar.foregroundColor, colors.textMain);
      expect(appBar.elevation, 0);
      expect(appBar.scrolledUnderElevation, 0);
      expect(appBar.shape, isNull);
      expect(appBar.toolbarHeight, 60);
      expect(appBar.systemOverlayStyle, isNotNull);
      expect(appBar.systemOverlayStyle!.statusBarColor, Colors.transparent);
      expect(
        appBar.systemOverlayStyle!.systemNavigationBarColor,
        colors.bgPage,
      );

      final snack = theme.snackBarTheme;
      expect(snack.actionTextColor, snackAction);
      expect(snack.backgroundColor, isNotNull);
      expect(
        _contrast(snack.actionTextColor!, snack.backgroundColor!),
        greaterThan(4.5),
      );
    }
    expect(
      light.appBarTheme.systemOverlayStyle!.statusBarIconBrightness,
      Brightness.dark,
    );
    expect(
      dark.appBarTheme.systemOverlayStyle!.statusBarIconBrightness,
      Brightness.light,
    );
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

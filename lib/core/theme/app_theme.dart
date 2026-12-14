import 'package:flutter/material.dart';

@immutable
class AppColors extends ThemeExtension<AppColors> {
  const AppColors({
    required this.bgPage,
    required this.bgSurface,
    required this.borderSubtle,
    required this.brandPrimary,
    required this.brandHover,
    required this.brandTint,
    required this.accentHarvest,
    required this.accentHarvestTint,
    required this.accentInfo,
    required this.textMain,
    required this.textMuted,
  });

  // 60% — Primary Canvas & Surfaces
  final Color bgPage;
  final Color bgSurface;
  final Color borderSubtle;

  // 30% — Brand & Structural Anchor
  final Color brandPrimary;
  final Color brandHover;
  final Color brandTint;
  final Color textMain;
  final Color textMuted;

  // 10% — Functional & AI Highlights
  final Color accentHarvest;
  final Color accentHarvestTint;
  final Color accentInfo;

  static const AppColors light = AppColors(
    bgPage: Color(0xFFF8FAFC),
    bgSurface: Color(0xFFFFFFFF),
    borderSubtle: Color(0xFFE2E8F0),
    brandPrimary: Color(0xFF166534),
    brandHover: Color(0xFF14532D),
    brandTint: Color(0xFFDCFCE7),
    accentHarvest: Color(0xFFD97706),
    accentHarvestTint: Color(0xFFFEF3C7),
    accentInfo: Color(0xFF0284C7),
    textMain: Color(0xFF0F172A),
    textMuted: Color(0xFF475569),
  );

  @override
  AppColors copyWith({
    Color? bgPage,
    Color? bgSurface,
    Color? borderSubtle,
    Color? brandPrimary,
    Color? brandHover,
    Color? brandTint,
    Color? accentHarvest,
    Color? accentHarvestTint,
    Color? accentInfo,
    Color? textMain,
    Color? textMuted,
  }) {
    return AppColors(
      bgPage: bgPage ?? this.bgPage,
      bgSurface: bgSurface ?? this.bgSurface,
      borderSubtle: borderSubtle ?? this.borderSubtle,
      brandPrimary: brandPrimary ?? this.brandPrimary,
      brandHover: brandHover ?? this.brandHover,
      brandTint: brandTint ?? this.brandTint,
      accentHarvest: accentHarvest ?? this.accentHarvest,
      accentHarvestTint: accentHarvestTint ?? this.accentHarvestTint,
      accentInfo: accentInfo ?? this.accentInfo,
      textMain: textMain ?? this.textMain,
      textMuted: textMuted ?? this.textMuted,
    );
  }

  @override
  AppColors lerp(ThemeExtension<AppColors>? other, double t) {
    if (other is! AppColors) return this;
    return AppColors(
      bgPage: Color.lerp(bgPage, other.bgPage, t)!,
      bgSurface: Color.lerp(bgSurface, other.bgSurface, t)!,
      borderSubtle: Color.lerp(borderSubtle, other.borderSubtle, t)!,
      brandPrimary: Color.lerp(brandPrimary, other.brandPrimary, t)!,
      brandHover: Color.lerp(brandHover, other.brandHover, t)!,
      brandTint: Color.lerp(brandTint, other.brandTint, t)!,
      accentHarvest: Color.lerp(accentHarvest, other.accentHarvest, t)!,
      accentHarvestTint:
          Color.lerp(accentHarvestTint, other.accentHarvestTint, t)!,
      accentInfo: Color.lerp(accentInfo, other.accentInfo, t)!,
      textMain: Color.lerp(textMain, other.textMain, t)!,
      textMuted: Color.lerp(textMuted, other.textMuted, t)!,
    );
  }
}

extension AppColorsBuildContext on BuildContext {
  AppColors get appColors =>
      Theme.of(this).extension<AppColors>() ?? AppColors.light;
}

class AppTheme {
  static const String myanmarFontFamily = 'NotoSansMyanmar';
  static const double myanmarLineHeight = 1.6;

  static ThemeData light({required String languageCode}) {
    const colors = AppColors.light;
    final isMyanmar = languageCode == 'my';

    final colorScheme = ColorScheme.fromSeed(
      seedColor: colors.brandPrimary,
      primary: colors.brandPrimary,
      onPrimary: Colors.white,
      primaryContainer: colors.brandTint,
      onPrimaryContainer: colors.brandHover,
      secondary: colors.accentHarvest,
      onSecondary: Colors.white,
      secondaryContainer: colors.accentHarvestTint,
      onSecondaryContainer: colors.textMain,
      tertiary: colors.accentInfo,
      onTertiary: Colors.white,
      surface: colors.bgSurface,
      onSurface: colors.textMain,
      onSurfaceVariant: colors.textMuted,
      outline: colors.borderSubtle,
    );

    final base = ThemeData(
      useMaterial3: true,
      colorScheme: colorScheme,
      scaffoldBackgroundColor: colors.bgPage,
      fontFamily: isMyanmar ? myanmarFontFamily : null,
      extensions: const <ThemeExtension<dynamic>>[colors],
      appBarTheme: AppBarTheme(
        backgroundColor: colors.bgSurface,
        foregroundColor: colors.textMain,
        elevation: 0,
        scrolledUnderElevation: 0,
        shape: Border(
          bottom: BorderSide(color: colors.borderSubtle, width: 1),
        ),
      ),
      cardTheme: CardThemeData(
        color: colors.bgSurface,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: BorderSide(color: colors.borderSubtle, width: 1),
        ),
      ),
      dividerTheme: DividerThemeData(
        color: colors.borderSubtle,
        thickness: 1,
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: colors.bgSurface,
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: BorderSide(color: colors.borderSubtle),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: BorderSide(color: colors.borderSubtle),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: BorderSide(color: colors.brandPrimary, width: 1.5),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: colors.brandPrimary,
          foregroundColor: Colors.white,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: colors.brandPrimary,
          side: BorderSide(color: colors.borderSubtle),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
          ),
        ),
      ),
    );

    final scaledTextTheme = base.textTheme.apply(
      fontFamily: isMyanmar ? myanmarFontFamily : null,
      bodyColor: colors.textMain,
      displayColor: colors.textMain,
    );

    final adjustedTextTheme = isMyanmar
        ? _withLineHeight(scaledTextTheme, myanmarLineHeight)
        : scaledTextTheme;

    return base.copyWith(textTheme: adjustedTextTheme);
  }

  static TextTheme _withLineHeight(TextTheme theme, double height) {
    TextStyle? apply(TextStyle? style) => style?.copyWith(height: height);
    return theme.copyWith(
      displayLarge: apply(theme.displayLarge),
      displayMedium: apply(theme.displayMedium),
      displaySmall: apply(theme.displaySmall),
      headlineLarge: apply(theme.headlineLarge),
      headlineMedium: apply(theme.headlineMedium),
      headlineSmall: apply(theme.headlineSmall),
      titleLarge: apply(theme.titleLarge),
      titleMedium: apply(theme.titleMedium),
      titleSmall: apply(theme.titleSmall),
      bodyLarge: apply(theme.bodyLarge),
      bodyMedium: apply(theme.bodyMedium),
      bodySmall: apply(theme.bodySmall),
      labelLarge: apply(theme.labelLarge),
      labelMedium: apply(theme.labelMedium),
      labelSmall: apply(theme.labelSmall),
    );
  }
}

import 'package:flutter/material.dart';

class AppTheme {
  static const String myanmarFontFamily = 'NotoSansMyanmar';
  static const double myanmarLineHeight = 1.6;

  static ThemeData light({required String languageCode}) {
    final isMyanmar = languageCode == 'my';
    final base = ThemeData(
      useMaterial3: true,
      colorSchemeSeed: const Color(0xFF2E7D32),
      fontFamily: isMyanmar ? myanmarFontFamily : null,
    );

    final scaledTextTheme = base.textTheme.apply(
      fontFamily: isMyanmar ? myanmarFontFamily : null,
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

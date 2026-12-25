import 'package:flutter/material.dart';

@immutable
class AppColors extends ThemeExtension<AppColors> {
  const AppColors({
    required this.bgPage,
    required this.bgSurface,
    required this.leafSurfaceAlt,
    required this.leafMist50,
    required this.leafMint200,
    required this.borderSubtle,
    required this.textMain,
    required this.textMuted,
    required this.brandPrimary,
    required this.brandTint,
    required this.leafMid,
    required this.shadowSoft,
    required this.accentHarvest,
    required this.accentHarvestTint,
    required this.accentInfo,
    required this.accentInfoTint,
  });

  final Color bgPage;
  final Color bgSurface;
  final Color leafSurfaceAlt;
  final Color leafMist50;
  final Color leafMint200;
  final Color borderSubtle;
  final Color textMain;
  final Color textMuted;
  final Color brandPrimary;
  final Color brandTint;
  final Color leafMid;
  final Color shadowSoft;
  final Color accentHarvest;
  final Color accentHarvestTint;
  final Color accentInfo;
  final Color accentInfoTint;

  static const AppColors light = AppColors(
    bgPage: Color(0xFFF2F8EE),
    bgSurface: Color(0xFFFFFFFF),
    leafSurfaceAlt: Color(0xFFF7FBF3),
    leafMist50: Color(0xFFEAF6E7),
    leafMint200: Color(0xFFC4E7C8),
    borderSubtle: Color(0xFFD6E7D4),
    textMain: Color(0xFF143327),
    textMuted: Color(0xFF51685B),
    brandPrimary: Color(0xFF075B46),
    brandTint: Color(0xFFDBF1DF),
    leafMid: Color(0xFF2F7D5B),
    shadowSoft: Color(0x14053D2E),
    accentHarvest: Color(0xFFD97706),
    accentHarvestTint: Color(0xFFFEF3C7),
    accentInfo: Color(0xFF0284C7),
    accentInfoTint: Color(0xFFE0F2FE),
  );

  @override
  AppColors copyWith({
    Color? bgPage,
    Color? bgSurface,
    Color? leafSurfaceAlt,
    Color? leafMist50,
    Color? leafMint200,
    Color? borderSubtle,
    Color? textMain,
    Color? textMuted,
    Color? brandPrimary,
    Color? brandTint,
    Color? leafMid,
    Color? shadowSoft,
    Color? accentHarvest,
    Color? accentHarvestTint,
    Color? accentInfo,
    Color? accentInfoTint,
  }) {
    return AppColors(
      bgPage: bgPage ?? this.bgPage,
      bgSurface: bgSurface ?? this.bgSurface,
      leafSurfaceAlt: leafSurfaceAlt ?? this.leafSurfaceAlt,
      leafMist50: leafMist50 ?? this.leafMist50,
      leafMint200: leafMint200 ?? this.leafMint200,
      borderSubtle: borderSubtle ?? this.borderSubtle,
      textMain: textMain ?? this.textMain,
      textMuted: textMuted ?? this.textMuted,
      brandPrimary: brandPrimary ?? this.brandPrimary,
      brandTint: brandTint ?? this.brandTint,
      leafMid: leafMid ?? this.leafMid,
      shadowSoft: shadowSoft ?? this.shadowSoft,
      accentHarvest: accentHarvest ?? this.accentHarvest,
      accentHarvestTint: accentHarvestTint ?? this.accentHarvestTint,
      accentInfo: accentInfo ?? this.accentInfo,
      accentInfoTint: accentInfoTint ?? this.accentInfoTint,
    );
  }

  @override
  AppColors lerp(ThemeExtension<AppColors>? other, double t) {
    if (other is! AppColors) return this;
    return AppColors(
      bgPage: Color.lerp(bgPage, other.bgPage, t)!,
      bgSurface: Color.lerp(bgSurface, other.bgSurface, t)!,
      leafSurfaceAlt: Color.lerp(leafSurfaceAlt, other.leafSurfaceAlt, t)!,
      leafMist50: Color.lerp(leafMist50, other.leafMist50, t)!,
      leafMint200: Color.lerp(leafMint200, other.leafMint200, t)!,
      borderSubtle: Color.lerp(borderSubtle, other.borderSubtle, t)!,
      textMain: Color.lerp(textMain, other.textMain, t)!,
      textMuted: Color.lerp(textMuted, other.textMuted, t)!,
      brandPrimary: Color.lerp(brandPrimary, other.brandPrimary, t)!,
      brandTint: Color.lerp(brandTint, other.brandTint, t)!,
      leafMid: Color.lerp(leafMid, other.leafMid, t)!,
      shadowSoft: Color.lerp(shadowSoft, other.shadowSoft, t)!,
      accentHarvest: Color.lerp(accentHarvest, other.accentHarvest, t)!,
      accentHarvestTint: Color.lerp(
        accentHarvestTint,
        other.accentHarvestTint,
        t,
      )!,
      accentInfo: Color.lerp(accentInfo, other.accentInfo, t)!,
      accentInfoTint: Color.lerp(accentInfoTint, other.accentInfoTint, t)!,
    );
  }
}

/// Shared spacing and shape tokens for pixel-consistent layouts.
abstract final class FarmLayout {
  static const double gutter = 16;
  static const double gapXs = 4;
  static const double gapSm = 8;
  static const double gapMd = 12;
  static const double gapLg = 16;
  static const double gapXl = 24;
  static const double radiusCard = 16;
  static const double radiusHero = 18;
  static const double radiusButton = 14;
  static const double radiusChip = 12;
}

extension AppColorsContext on BuildContext {
  AppColors get appColors =>
      Theme.of(this).extension<AppColors>() ?? AppColors.light;
}

class AppTheme {
  static ThemeData light({String languageCode = 'my'}) {
    const colors = AppColors.light;
    final isMyanmar = languageCode == 'my';
    final lineHeight = isMyanmar ? 1.5 : 1.4;
    final fontFamily = isMyanmar ? 'NotoSansMyanmar' : 'NotoSans';
    final fontFallback = isMyanmar ? ['NotoSans'] : ['NotoSansMyanmar'];

    final baseScheme =
        ColorScheme.fromSeed(
          seedColor: colors.brandPrimary,
          brightness: Brightness.light,
          surface: colors.bgSurface,
        ).copyWith(
          primary: colors.brandPrimary,
          onPrimary: Colors.white,
          secondary: colors.accentInfo,
          onSecondary: Colors.white,
          surface: colors.bgSurface,
          onSurface: colors.textMain,
          outline: colors.borderSubtle,
        );

    final baseTextTheme = ThemeData.light().textTheme.apply(
      fontFamily: fontFamily,
      fontFamilyFallback: fontFallback,
      bodyColor: colors.textMain,
      displayColor: colors.textMain,
    );

    final textTheme = baseTextTheme.copyWith(
      headlineSmall: baseTextTheme.headlineSmall?.copyWith(
        fontSize: 22,
        fontWeight: FontWeight.w600,
        height: lineHeight,
      ),
      titleLarge: baseTextTheme.titleLarge?.copyWith(
        fontSize: 20,
        fontWeight: FontWeight.w600,
        height: lineHeight,
      ),
      titleMedium: baseTextTheme.titleMedium?.copyWith(
        fontSize: 16.5,
        fontWeight: FontWeight.w600,
        height: lineHeight,
      ),
      titleSmall: baseTextTheme.titleSmall?.copyWith(
        fontSize: 15,
        fontWeight: FontWeight.w500,
        height: lineHeight,
      ),
      bodyLarge: baseTextTheme.bodyLarge?.copyWith(
        fontSize: 16,
        fontWeight: FontWeight.w400,
        height: lineHeight,
      ),
      bodyMedium: baseTextTheme.bodyMedium?.copyWith(
        fontSize: 15,
        fontWeight: FontWeight.w400,
        height: lineHeight,
      ),
      bodySmall: baseTextTheme.bodySmall?.copyWith(
        fontSize: 13,
        fontWeight: FontWeight.w400,
        height: lineHeight,
      ),
      labelLarge: baseTextTheme.labelLarge?.copyWith(
        fontSize: 14.5,
        fontWeight: FontWeight.w500,
        height: lineHeight,
      ),
    );

    WidgetStateProperty<Color?> pressOverlay(
      Color color, {
      double pressed = 0.14,
    }) {
      return WidgetStateProperty.resolveWith((states) {
        if (states.contains(WidgetState.pressed)) {
          return color.withValues(alpha: pressed);
        }
        if (states.contains(WidgetState.hovered) ||
            states.contains(WidgetState.focused)) {
          return color.withValues(alpha: 0.07);
        }
        return null;
      });
    }

    const pressAnimation = Duration(milliseconds: 150);

    final filledStyle =
        FilledButton.styleFrom(
          backgroundColor: colors.brandPrimary,
          foregroundColor: Colors.white,
          minimumSize: const Size(0, 54),
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
        ).merge(
          ButtonStyle(
            animationDuration: pressAnimation,
            overlayColor: pressOverlay(Colors.white, pressed: 0.2),
            elevation: WidgetStateProperty.resolveWith(
              (states) => states.contains(WidgetState.pressed) ? 1 : 0,
            ),
            shadowColor: WidgetStatePropertyAll(colors.shadowSoft),
          ),
        );

    return ThemeData(
      useMaterial3: true,
      colorScheme: baseScheme,
      scaffoldBackgroundColor: colors.bgPage,
      fontFamily: fontFamily,
      fontFamilyFallback: fontFallback,
      textTheme: textTheme,
      extensions: const [colors],
      splashFactory: InkRipple.splashFactory,
      splashColor: colors.brandPrimary.withValues(alpha: 0.10),
      highlightColor: colors.brandPrimary.withValues(alpha: 0.06),
      appBarTheme: AppBarTheme(
        backgroundColor: colors.bgSurface,
        foregroundColor: colors.textMain,
        elevation: 0,
        scrolledUnderElevation: 0,
        surfaceTintColor: Colors.transparent,
        toolbarHeight: 60,
        titleTextStyle: TextStyle(
          color: colors.textMain,
          fontFamily: fontFamily,
          fontFamilyFallback: fontFallback,
          fontSize: 17,
          fontWeight: FontWeight.w600,
        ),
        shape: Border(bottom: BorderSide(color: colors.borderSubtle, width: 1)),
      ),
      cardTheme: CardThemeData(
        color: colors.bgSurface,
        elevation: 0,
        margin: EdgeInsets.zero,
        surfaceTintColor: Colors.transparent,
        shadowColor: colors.shadowSoft,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(color: colors.borderSubtle, width: 1),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(style: filledStyle),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style:
            OutlinedButton.styleFrom(
              foregroundColor: colors.brandPrimary,
              minimumSize: const Size(0, 52),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              side: BorderSide(color: colors.borderSubtle, width: 1.2),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
            ).merge(
              ButtonStyle(
                animationDuration: pressAnimation,
                overlayColor: pressOverlay(colors.brandPrimary),
              ),
            ),
      ),
      textButtonTheme: TextButtonThemeData(
        style:
            TextButton.styleFrom(
              foregroundColor: colors.brandPrimary,
              minimumSize: const Size(0, 44),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ).merge(
              ButtonStyle(
                animationDuration: pressAnimation,
                overlayColor: pressOverlay(colors.brandPrimary, pressed: 0.12),
              ),
            ),
      ),
      iconButtonTheme: IconButtonThemeData(
        style:
            IconButton.styleFrom(
              foregroundColor: colors.brandPrimary,
              minimumSize: const Size(44, 44),
            ).merge(
              ButtonStyle(
                animationDuration: pressAnimation,
                overlayColor: pressOverlay(colors.brandPrimary, pressed: 0.12),
              ),
            ),
      ),
      segmentedButtonTheme: SegmentedButtonThemeData(
        style: ButtonStyle(
          minimumSize: const WidgetStatePropertyAll(Size(0, 46)),
          shape: WidgetStatePropertyAll(
            RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          ),
          animationDuration: pressAnimation,
          overlayColor: pressOverlay(colors.brandPrimary, pressed: 0.10),
        ),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: colors.leafSurfaceAlt,
        selectedColor: colors.brandTint,
        disabledColor: colors.bgPage,
        side: BorderSide(color: colors.borderSubtle),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        labelStyle: TextStyle(
          color: colors.textMain,
          fontFamily: fontFamily,
          fontFamilyFallback: fontFallback,
          fontSize: 13.5,
          fontWeight: FontWeight.w500,
        ),
        secondaryLabelStyle: TextStyle(
          color: colors.brandPrimary,
          fontFamily: fontFamily,
          fontFamilyFallback: fontFallback,
          fontSize: 13.5,
          fontWeight: FontWeight.w600,
        ),
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
        checkmarkColor: colors.brandPrimary,
        pressElevation: 1,
        elevation: 0,
      ),
      dividerTheme: DividerThemeData(
        color: colors.borderSubtle,
        thickness: 1,
        space: 1,
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: colors.bgSurface,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: colors.bgSurface,
        modalBackgroundColor: colors.bgSurface,
        surfaceTintColor: Colors.transparent,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(
        color: colors.brandPrimary,
        linearTrackColor: colors.leafMint200,
        circularTrackColor: colors.leafMist50,
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: colors.bgSurface,
        indicatorColor: colors.brandTint,
        elevation: 0,
        surfaceTintColor: Colors.transparent,
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return TextStyle(
            fontFamily: fontFamily,
            fontFamilyFallback: fontFallback,
            fontSize: 12,
            fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
            color: selected ? colors.brandPrimary : colors.textMuted,
          );
        }),
        iconTheme: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return IconThemeData(
            color: selected ? colors.brandPrimary : colors.textMuted,
          );
        }),
      ),
      navigationRailTheme: NavigationRailThemeData(
        backgroundColor: colors.bgSurface,
        indicatorColor: colors.brandTint,
        selectedIconTheme: IconThemeData(color: colors.brandPrimary),
        unselectedIconTheme: IconThemeData(color: colors.textMuted),
        selectedLabelTextStyle: TextStyle(
          color: colors.brandPrimary,
          fontFamily: fontFamily,
          fontFamilyFallback: fontFallback,
          fontWeight: FontWeight.w600,
        ),
        unselectedLabelTextStyle: TextStyle(
          color: colors.textMuted,
          fontFamily: fontFamily,
          fontFamilyFallback: fontFallback,
          fontWeight: FontWeight.w500,
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: colors.leafSurfaceAlt,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 14,
          vertical: 14,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: colors.borderSubtle),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: colors.borderSubtle),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: colors.brandPrimary, width: 1.6),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: colors.textMain,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
      listTileTheme: ListTileThemeData(
        iconColor: colors.brandPrimary,
        textColor: colors.textMain,
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
        minVerticalPadding: 8,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
    );
  }
}

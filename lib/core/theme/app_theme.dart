import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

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
    required this.brandStrong,
    required this.onBrand,
    required this.brandTint,
    required this.leafMid,
    required this.shadowSoft,
    required this.accentHarvest,
    required this.accentHarvestTint,
    required this.accentInfo,
    required this.accentInfoTint,
    this.matteCardSurface = const Color(0xFFFBFCFA),
    this.glassSurface = const Color(0xB8FFFFFF),
    this.glassBorder = const Color(0xFFD6E6DA),
    this.glassHighlight = const Color(0x66FFFFFF),
    this.glassGlow = const Color(0x332F7D5B),
    this.ambientGlowPrimary = const Color(0x262F7D5B),
    this.ambientGlowSecondary = const Color(0x1A176F96),
    this.backgroundScrim = const Color(0xA6F3F6F2),
    this.heroStart = const Color(0xFF2F7D5B),
    this.heroEnd = const Color(0xFF33805D),
    this.onHero = const Color(0xFFFFFFFF),
    this.notificationRed = const Color(0xFFB3261E),
  });

  final Color bgPage;
  final Color bgSurface;
  final Color leafSurfaceAlt;
  final Color leafMist50;
  final Color leafMint200;
  final Color borderSubtle;
  final Color textMain;
  final Color textMuted;

  /// Medium green primary action fill used for brand buttons and highlights.
  final Color brandPrimary;

  /// Deep brand-green ink for text, icons and focus states on light surfaces.
  final Color brandStrong;

  /// High-contrast ink drawn on top of [brandPrimary] fills.
  final Color onBrand;
  final Color brandTint;
  final Color leafMid;
  final Color shadowSoft;
  final Color accentHarvest;
  final Color accentHarvestTint;
  final Color accentInfo;
  final Color accentInfoTint;

  /// Flat matte card surface for dense product and order lists. Calm sage in
  /// light mode and deep forest in dark mode; no gradient sheen or glow.
  final Color matteCardSurface;

  /// Frosted glass tint, bright edge, sheen and colored glow.
  final Color glassSurface;
  final Color glassBorder;
  final Color glassHighlight;
  final Color glassGlow;

  /// Theme-aware wash over the paddy background photo so content stays
  /// readable while the image remains visibly part of the canvas.
  final Color backgroundScrim;

  /// Low-alpha radial halo tokens painted by [FarmAmbientBackground].
  final Color ambientGlowPrimary;
  final Color ambientGlowSecondary;

  /// Full-bleed hero gradient and the foreground color that stays legible on it.
  final Color heroStart;
  final Color heroEnd;
  final Color onHero;

  /// Deep red fill for numeric notification badges; pair with white ink.
  final Color notificationRed;

  static const AppColors light = AppColors(
    bgPage: Color(0xFFF3F6F2),
    bgSurface: Color(0xFFFFFFFF),
    leafSurfaceAlt: Color(0xFFF8FAF7),
    leafMist50: Color(0xFFEAF1EB),
    leafMint200: Color(0xFFC9DECF),
    borderSubtle: Color(0xFFD3DFD5),
    textMain: Color(0xFF18261D),
    textMuted: Color(0xFF56665B),
    brandPrimary: Color(0xFF2F7D5B),
    brandStrong: Color(0xFF1E5B42),
    onBrand: Color(0xFFFFFFFF),
    brandTint: Color(0xFFDCEBE0),
    leafMid: Color(0xFF2F7D5B),
    shadowSoft: Color(0x140E261B),
    accentHarvest: Color(0xFF9A5A08),
    accentHarvestTint: Color(0xFFFBEFD9),
    accentInfo: Color(0xFF176F96),
    accentInfoTint: Color(0xFFE1F1F7),
    matteCardSurface: Color(0xFFFBFCFA),
    glassSurface: Color(0xB8FFFFFF),
    glassBorder: Color(0xFFD6E6DA),
    glassHighlight: Color(0x66FFFFFF),
    glassGlow: Color(0x332F7D5B),
    ambientGlowPrimary: Color(0x262F7D5B),
    ambientGlowSecondary: Color(0x1A176F96),
    backgroundScrim: Color(0xA6F3F6F2),
    heroStart: Color(0xFF2F7D5B),
    heroEnd: Color(0xFF33805D),
    onHero: Color(0xFFFFFFFF),
    notificationRed: Color(0xFFB3261E),
  );

  static const AppColors dark = AppColors(
    bgPage: Color(0xFF111713),
    bgSurface: Color(0xFF171F1A),
    leafSurfaceAlt: Color(0xFF141B16),
    leafMist50: Color(0xFF1C2720),
    leafMint200: Color(0xFF2A3A30),
    borderSubtle: Color(0xFF2F3D34),
    textMain: Color(0xFFDCE5DE),
    textMuted: Color(0xFFA2B0A6),
    brandPrimary: Color(0xFF5F9C7D),
    brandStrong: Color(0xFF73A188),
    onBrand: Color(0xFF08150E),
    brandTint: Color(0xFF22362A),
    leafMid: Color(0xFF4F7E64),
    shadowSoft: Color(0x80000000),
    accentHarvest: Color(0xFFC6924D),
    accentHarvestTint: Color(0xFF33291A),
    accentInfo: Color(0xFF7CAEBF),
    accentInfoTint: Color(0xFF1B2C33),
    matteCardSurface: Color(0xFF1A241E),
    glassSurface: Color(0xB81A221D),
    glassBorder: Color(0xFF41574A),
    glassHighlight: Color(0x33FFFFFF),
    glassGlow: Color(0x405F9C7D),
    ambientGlowPrimary: Color(0x335F9C7D),
    ambientGlowSecondary: Color(0x267CAEBF),
    backgroundScrim: Color(0xB3111713),
    heroStart: Color(0xFF274B39),
    heroEnd: Color(0xFF1F3B2E),
    onHero: Color(0xFFE7EFE9),
    notificationRed: Color(0xFFCC3333),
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
    Color? brandStrong,
    Color? onBrand,
    Color? brandTint,
    Color? leafMid,
    Color? shadowSoft,
    Color? accentHarvest,
    Color? accentHarvestTint,
    Color? accentInfo,
    Color? accentInfoTint,
    Color? matteCardSurface,
    Color? glassSurface,
    Color? glassBorder,
    Color? glassHighlight,
    Color? glassGlow,
    Color? backgroundScrim,
    Color? ambientGlowPrimary,
    Color? ambientGlowSecondary,
    Color? heroStart,
    Color? heroEnd,
    Color? onHero,
    Color? notificationRed,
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
      brandStrong: brandStrong ?? this.brandStrong,
      onBrand: onBrand ?? this.onBrand,
      brandTint: brandTint ?? this.brandTint,
      leafMid: leafMid ?? this.leafMid,
      shadowSoft: shadowSoft ?? this.shadowSoft,
      accentHarvest: accentHarvest ?? this.accentHarvest,
      accentHarvestTint: accentHarvestTint ?? this.accentHarvestTint,
      accentInfo: accentInfo ?? this.accentInfo,
      accentInfoTint: accentInfoTint ?? this.accentInfoTint,
      matteCardSurface: matteCardSurface ?? this.matteCardSurface,
      glassSurface: glassSurface ?? this.glassSurface,
      glassBorder: glassBorder ?? this.glassBorder,
      glassHighlight: glassHighlight ?? this.glassHighlight,
      glassGlow: glassGlow ?? this.glassGlow,
      backgroundScrim: backgroundScrim ?? this.backgroundScrim,
      ambientGlowPrimary: ambientGlowPrimary ?? this.ambientGlowPrimary,
      ambientGlowSecondary: ambientGlowSecondary ?? this.ambientGlowSecondary,
      heroStart: heroStart ?? this.heroStart,
      heroEnd: heroEnd ?? this.heroEnd,
      onHero: onHero ?? this.onHero,
      notificationRed: notificationRed ?? this.notificationRed,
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
      brandStrong: Color.lerp(brandStrong, other.brandStrong, t)!,
      onBrand: Color.lerp(onBrand, other.onBrand, t)!,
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
      matteCardSurface: Color.lerp(
        matteCardSurface,
        other.matteCardSurface,
        t,
      )!,
      glassSurface: Color.lerp(glassSurface, other.glassSurface, t)!,
      glassBorder: Color.lerp(glassBorder, other.glassBorder, t)!,
      glassHighlight: Color.lerp(glassHighlight, other.glassHighlight, t)!,
      glassGlow: Color.lerp(glassGlow, other.glassGlow, t)!,
      backgroundScrim: Color.lerp(backgroundScrim, other.backgroundScrim, t)!,
      ambientGlowPrimary: Color.lerp(
        ambientGlowPrimary,
        other.ambientGlowPrimary,
        t,
      )!,
      ambientGlowSecondary: Color.lerp(
        ambientGlowSecondary,
        other.ambientGlowSecondary,
        t,
      )!,
      heroStart: Color.lerp(heroStart, other.heroStart, t)!,
      heroEnd: Color.lerp(heroEnd, other.heroEnd, t)!,
      onHero: Color.lerp(onHero, other.onHero, t)!,
      notificationRed: Color.lerp(notificationRed, other.notificationRed, t)!,
    );
  }
}

/// Strict 8-point spacing scale. The legacy `gap*` aliases stay available for
/// existing screens while new work uses the numbered steps.
abstract final class FarmSpace {
  static const double x1 = 8;
  static const double x2 = 16;
  static const double x3 = 24;
  static const double x4 = 32;
  static const double x5 = 40;
  static const double x6 = 48;
}

/// Shared spacing and shape tokens for pixel-consistent layouts.
abstract final class FarmLayout {
  static const double grid = 8;
  static const double gutter = FarmSpace.x2;
  static const double gapXs = 4;
  static const double gapSm = 8;
  static const double gapMd = 12;
  static const double gapLg = 16;
  static const double gapXl = 24;
  static const double radiusCard = 16;
  static const double radiusHero = 20;
  static const double radiusButton = 14;
  static const double radiusChip = 12;
}

/// Named type steps layered on top of the theme text styles.
abstract final class FarmTypeScale {
  static const double display = 28;
  static const double headline = 22;
  static const double title = 18;
  static const double subtitle = 16;
  static const double body = 15;
  static const double bodySmall = 13;
  static const double label = 13;
}

extension AppColorsContext on BuildContext {
  AppColors get appColors =>
      Theme.of(this).extension<AppColors>() ??
      (Theme.of(this).brightness == Brightness.dark
          ? AppColors.dark
          : AppColors.light);
}

class AppTheme {
  static ThemeData light({String languageCode = 'my'}) =>
      _build(AppColors.light, Brightness.light, languageCode);

  static ThemeData dark({String languageCode = 'my'}) =>
      _build(AppColors.dark, Brightness.dark, languageCode);

  static ThemeData _build(
    AppColors colors,
    Brightness brightness,
    String languageCode,
  ) {
    final isDark = brightness == Brightness.dark;
    final isMyanmar = languageCode == 'my';
    final lineHeight = isMyanmar ? 1.5 : 1.4;
    final fontFamily = isMyanmar ? 'NotoSansMyanmar' : 'NotoSans';
    final fontFallback = isMyanmar ? ['NotoSans'] : ['NotoSansMyanmar'];
    final statusOverlayStyle =
        (isDark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark)
            .copyWith(
              statusBarColor: Colors.transparent,
              systemNavigationBarColor: colors.bgPage,
              systemNavigationBarIconBrightness: isDark
                  ? Brightness.light
                  : Brightness.dark,
            );

    final baseScheme =
        ColorScheme.fromSeed(
          seedColor: colors.brandStrong,
          brightness: brightness,
          surface: colors.bgSurface,
        ).copyWith(
          primary: colors.brandStrong,
          onPrimary: isDark ? colors.onBrand : Colors.white,
          secondary: colors.accentInfo,
          onSecondary: isDark ? colors.onBrand : Colors.white,
          surface: colors.bgSurface,
          onSurface: colors.textMain,
          onSurfaceVariant: colors.textMuted,
          outline: colors.borderSubtle,
          error: isDark ? const Color(0xFFFFB4AB) : const Color(0xFFBA1A1A),
        );

    final baseTextTheme = (isDark ? ThemeData.dark() : ThemeData.light())
        .textTheme
        .apply(
          fontFamily: fontFamily,
          fontFamilyFallback: fontFallback,
          bodyColor: colors.textMain,
          displayColor: colors.textMain,
        );

    final textTheme = baseTextTheme.copyWith(
      displaySmall: baseTextTheme.displaySmall?.copyWith(
        fontSize: FarmTypeScale.display,
        fontWeight: FontWeight.w700,
        height: isMyanmar ? 1.35 : 1.2,
      ),
      headlineMedium: baseTextTheme.headlineMedium?.copyWith(
        fontSize: 24,
        fontWeight: FontWeight.w700,
        height: isMyanmar ? 1.4 : 1.25,
      ),
      headlineSmall: baseTextTheme.headlineSmall?.copyWith(
        fontSize: FarmTypeScale.headline,
        fontWeight: FontWeight.w600,
        height: isMyanmar ? 1.45 : 1.3,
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
      labelMedium: baseTextTheme.labelMedium?.copyWith(
        fontSize: 12.5,
        fontWeight: FontWeight.w600,
        height: lineHeight,
      ),
      labelSmall: baseTextTheme.labelSmall?.copyWith(
        fontSize: 11.5,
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

    final onBrand = colors.onBrand;
    final filledStyle =
        FilledButton.styleFrom(
          backgroundColor: colors.brandPrimary,
          foregroundColor: onBrand,
          minimumSize: const Size(0, 54),
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(FarmLayout.radiusButton),
          ),
        ).merge(
          ButtonStyle(
            animationDuration: pressAnimation,
            overlayColor: pressOverlay(onBrand, pressed: 0.20),
            elevation: WidgetStateProperty.resolveWith(
              (states) => states.contains(WidgetState.pressed) ? 1 : 0,
            ),
            shadowColor: WidgetStatePropertyAll(colors.shadowSoft),
          ),
        );

    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      colorScheme: baseScheme,
      scaffoldBackgroundColor: colors.bgPage,
      fontFamily: fontFamily,
      fontFamilyFallback: fontFallback,
      textTheme: textTheme,
      extensions: [colors],
      splashFactory: InkRipple.splashFactory,
      splashColor: colors.brandStrong.withValues(alpha: 0.10),
      highlightColor: colors.brandStrong.withValues(alpha: 0.06),
      appBarTheme: AppBarTheme(
        backgroundColor: colors.bgPage,
        foregroundColor: colors.textMain,
        elevation: 0,
        scrolledUnderElevation: 0,
        surfaceTintColor: Colors.transparent,
        systemOverlayStyle: statusOverlayStyle,
        toolbarHeight: 60,
        iconTheme: IconThemeData(color: colors.brandStrong),
        titleTextStyle: TextStyle(
          color: colors.textMain,
          fontFamily: fontFamily,
          fontFamilyFallback: fontFallback,
          fontSize: 17,
          fontWeight: FontWeight.w600,
        ),
      ),
      cardTheme: CardThemeData(
        color: colors.bgSurface,
        elevation: 0,
        margin: EdgeInsets.zero,
        surfaceTintColor: Colors.transparent,
        shadowColor: colors.shadowSoft,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(FarmLayout.radiusCard),
          side: BorderSide(color: colors.borderSubtle, width: 1),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(style: filledStyle),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style:
            OutlinedButton.styleFrom(
              foregroundColor: colors.brandStrong,
              minimumSize: const Size(0, 52),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              side: BorderSide(color: colors.borderSubtle, width: 1.2),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(FarmLayout.radiusButton),
              ),
            ).merge(
              ButtonStyle(
                animationDuration: pressAnimation,
                overlayColor: pressOverlay(colors.brandStrong),
              ),
            ),
      ),
      textButtonTheme: TextButtonThemeData(
        style:
            TextButton.styleFrom(
              foregroundColor: colors.brandStrong,
              minimumSize: const Size(0, 44),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ).merge(
              ButtonStyle(
                animationDuration: pressAnimation,
                overlayColor: pressOverlay(colors.brandStrong, pressed: 0.12),
              ),
            ),
      ),
      iconButtonTheme: IconButtonThemeData(
        style:
            IconButton.styleFrom(
              foregroundColor: colors.brandStrong,
              minimumSize: const Size(44, 44),
            ).merge(
              ButtonStyle(
                animationDuration: pressAnimation,
                overlayColor: pressOverlay(colors.brandStrong, pressed: 0.12),
              ),
            ),
      ),
      segmentedButtonTheme: SegmentedButtonThemeData(
        style: ButtonStyle(
          minimumSize: const WidgetStatePropertyAll(Size(0, 46)),
          shape: WidgetStatePropertyAll(
            RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(FarmLayout.radiusButton),
            ),
          ),
          animationDuration: pressAnimation,
          overlayColor: pressOverlay(colors.brandStrong, pressed: 0.10),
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
          color: colors.brandStrong,
          fontFamily: fontFamily,
          fontFamilyFallback: fontFallback,
          fontSize: 13.5,
          fontWeight: FontWeight.w600,
        ),
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
        checkmarkColor: colors.brandStrong,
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
        color: colors.brandStrong,
        linearTrackColor: colors.leafMint200,
        circularTrackColor: colors.leafMist50,
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: colors.bgSurface,
        // The shell draws a sliding frosted-glass capsule behind the selected
        // destination, so the stock Material indicator stays transparent.
        indicatorColor: Colors.transparent,
        elevation: 0,
        surfaceTintColor: Colors.transparent,
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return TextStyle(
            fontFamily: fontFamily,
            fontFamilyFallback: fontFallback,
            fontSize: 12,
            fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
            color: selected ? colors.brandStrong : colors.textMuted,
          );
        }),
        iconTheme: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return IconThemeData(
            color: selected ? colors.brandStrong : colors.textMuted,
          );
        }),
      ),
      navigationRailTheme: NavigationRailThemeData(
        backgroundColor: colors.bgSurface,
        indicatorColor: colors.brandTint,
        selectedIconTheme: IconThemeData(color: colors.brandStrong),
        unselectedIconTheme: IconThemeData(color: colors.textMuted),
        selectedLabelTextStyle: TextStyle(
          color: colors.brandStrong,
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
          borderRadius: BorderRadius.circular(FarmLayout.radiusButton),
          borderSide: BorderSide(color: colors.borderSubtle),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(FarmLayout.radiusButton),
          borderSide: BorderSide(color: colors.borderSubtle),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(FarmLayout.radiusButton),
          borderSide: BorderSide(color: colors.brandStrong, width: 1.6),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: isDark ? colors.leafMist50 : colors.textMain,
        contentTextStyle: TextStyle(
          color: isDark ? colors.textMain : Colors.white,
          fontFamily: fontFamily,
          fontFamilyFallback: fontFallback,
        ),
        actionTextColor: isDark ? colors.brandPrimary : colors.brandTint,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
      listTileTheme: ListTileThemeData(
        iconColor: colors.brandStrong,
        textColor: colors.textMain,
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
        minVerticalPadding: 8,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
    );
  }
}

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taung_thu_meit_swe/core/theme/app_theme.dart';
import 'package:taung_thu_meit_swe/core/widgets/farm_ui_kit.dart';

void main() {
  test(
    'farm palette uses matte medium green with small warm and blue accents',
    () {
      const colors = AppColors.light;
      const dark = AppColors.dark;
      expect(colors.bgPage, const Color(0xFFF3F6F2));
      expect(colors.bgSurface, const Color(0xFFFFFFFF));
      expect(colors.leafSurfaceAlt, const Color(0xFFF8FAF7));
      expect(colors.leafMist50, const Color(0xFFEAF1EB));
      expect(colors.leafMint200, const Color(0xFFC9DECF));
      expect(colors.borderSubtle, const Color(0xFFD3DFD5));
      expect(colors.brandPrimary, const Color(0xFF2F7D5B));
      expect(colors.brandStrong, const Color(0xFF1E5B42));
      expect(colors.onBrand, const Color(0xFFFFFFFF));
      expect(colors.brandTint, const Color(0xFFDCEBE0));
      expect(colors.glassSurface, const Color(0xF0FFFFFF));
      expect(colors.glassBorder, const Color(0xFFD5E1D7));
      expect(colors.glassHighlight, const Color(0x24FFFFFF));
      expect(colors.heroStart, const Color(0xFF2F7D5B));
      expect(colors.heroEnd, const Color(0xFF33805D));
      expect(colors.onHero, const Color(0xFFFFFFFF));
      expect(colors.accentHarvest, const Color(0xFF9A5A08));
      expect(colors.accentHarvestTint, const Color(0xFFFBEFD9));
      expect(colors.accentInfo, const Color(0xFF176F96));
      expect(colors.accentInfoTint, const Color(0xFFE1F1F7));
      expect(
        colors.copyWith(brandPrimary: Colors.black).brandPrimary,
        Colors.black,
      );
      expect(
        colors.copyWith(brandStrong: Colors.black).brandStrong,
        Colors.black,
      );
      expect(colors.lerp(colors, 0.5).bgPage, colors.bgPage);
      expect(colors.lerp(AppColors.dark, 0.5).onBrand, isNotNull);

      // Dark mode uses muted sage tokens and more opaque neutral glass.
      expect(dark.bgPage, const Color(0xFF111713));
      expect(dark.bgSurface, const Color(0xFF171F1A));
      expect(dark.brandPrimary, const Color(0xFF5F9C7D));
      expect(dark.brandStrong, const Color(0xFF73A188));
      expect(dark.onBrand, const Color(0xFF08150E));
      expect(dark.glassSurface, const Color(0xF01A221D));
      expect(dark.glassBorder, const Color(0xFF33433A));
      expect(dark.glassHighlight, const Color(0x14FFFFFF));
      expect(dark.heroStart, const Color(0xFF274B39));
      expect(dark.heroEnd, const Color(0xFF1F3B2E));
      expect(dark.onHero, const Color(0xFFE7EFE9));
    },
  );

  testWidgets('FarmAmbientBackground is a flat canvas with no glow layers', (
    tester,
  ) async {
    for (final (theme, expected) in [
      (AppTheme.light(), AppColors.light.bgPage),
      (AppTheme.dark(), AppColors.dark.bgPage),
    ]) {
      await tester.pumpWidget(
        MaterialApp(
          theme: theme,
          home: const FarmAmbientBackground(
            child: SizedBox(key: Key('flat_canvas_child')),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final farm = find.byType(FarmAmbientBackground);
      expect(farm, findsOneWidget);
      expect(find.byKey(const Key('flat_canvas_child')), findsOneWidget);
      final colored = find.descendant(
        of: farm,
        matching: find.byType(ColoredBox),
      );
      expect(colored, findsOneWidget);
      expect(tester.widget<ColoredBox>(colored).color, expected);
      expect(
        find.descendant(of: farm, matching: find.byType(DecoratedBox)),
        findsNothing,
      );
      expect(
        find.descendant(of: farm, matching: find.byType(BackdropFilter)),
        findsNothing,
      );
    }
  });

  testWidgets('glass chrome defaults to restrained blur without dark sheen', (
    tester,
  ) async {
    for (final (theme, isDark) in [
      (AppTheme.light(), false),
      (AppTheme.dark(), true),
    ]) {
      await tester.pumpWidget(
        MaterialApp(
          theme: theme,
          home: const Scaffold(
            body: FarmGlassSurface(
              key: Key('glass_surface'),
              child: Text('Glass body'),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final glassFinder = find.byKey(const Key('glass_surface'));
      expect(tester.widget<FarmGlassSurface>(glassFinder).blur, 12);
      final sheen = find.descendant(
        of: glassFinder,
        matching: find.byType(Positioned),
      );
      expect(sheen, isDark ? findsNothing : findsOneWidget);
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('farm kit renders rounded green surfaces with large targets', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(360, 640));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: Scaffold(
          body: SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                FarmCard(
                  key: const Key('kit_card'),
                  child: const Text('Card body'),
                ),
                const SizedBox(height: 12),
                FarmActionButton(
                  buttonKey: const Key('kit_primary'),
                  label: 'Primary action',
                  icon: Icons.check,
                  onPressed: () {},
                ),
                const SizedBox(height: 12),
                const FarmPill(label: 'In stock', icon: Icons.inventory_2),
                const SizedBox(height: 12),
                const FarmTipBanner(
                  icon: Icons.wb_sunny_outlined,
                  label: 'Today’s tip',
                  text: 'Water early in the morning.',
                ),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final cardFinder = find.byKey(const Key('kit_card'));
    expect(tester.widget(cardFinder), isA<FarmCard>());
    expect(
      find.descendant(of: cardFinder, matching: find.byType(BackdropFilter)),
      findsOneWidget,
    );
    final card = tester.widget<Card>(
      find.descendant(of: cardFinder, matching: find.byType(Card)),
    );
    final shape = card.shape! as RoundedRectangleBorder;
    expect(shape.borderRadius, BorderRadius.circular(16));
    expect(card.color, Colors.transparent);
    final primary = tester.widget<FilledButton>(
      find.byKey(const Key('kit_primary')),
    );
    expect(
      primary.style!.backgroundColor!.resolve({}),
      AppColors.light.brandPrimary,
    );
    expect(
      primary.style!.foregroundColor!.resolve({}),
      AppColors.light.onBrand,
    );
    expect(tester.getSize(find.byKey(const Key('kit_primary'))).height, 54);
    expect(find.text('Card body'), findsOneWidget);
    expect(find.text('In stock'), findsOneWidget);
    expect(find.text('Water early in the morning.'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('farm action variants keep accessible heights', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: Scaffold(
          body: Column(
            children: [
              FarmActionButton(
                buttonKey: const Key('soft_button'),
                label: 'Soft',
                variant: FarmButtonVariant.soft,
                onPressed: () {},
              ),
              FarmActionButton(
                buttonKey: const Key('outline_button'),
                label: 'Outline',
                variant: FarmButtonVariant.outline,
                onPressed: () {},
              ),
              FarmActionButton(
                buttonKey: const Key('text_button'),
                label: 'Text',
                variant: FarmButtonVariant.text,
                expand: false,
                onPressed: () {},
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(
      tester.getSize(find.byKey(const Key('soft_button'))).height,
      greaterThanOrEqualTo(44),
    );
    expect(
      tester.getSize(find.byKey(const Key('outline_button'))).height,
      greaterThanOrEqualTo(44),
    );
    expect(
      tester.getSize(find.byKey(const Key('text_button'))).height,
      greaterThanOrEqualTo(44),
    );
    expect(tester.takeException(), isNull);
  });
}

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taung_thu_meit_swe/core/theme/app_theme.dart';
import 'package:taung_thu_meit_swe/core/widgets/farm_ui_kit.dart';

void main() {
  test(
    'farm palette keeps a pale green base with small warm and blue accents',
    () {
      const colors = AppColors.light;
      expect(colors.bgPage, const Color(0xFFF2F8EE));
      expect(colors.bgSurface, const Color(0xFFFFFFFF));
      expect(colors.leafSurfaceAlt, const Color(0xFFF7FBF3));
      expect(colors.leafMist50, const Color(0xFFEAF6E7));
      expect(colors.borderSubtle, const Color(0xFFD6E7D4));
      expect(colors.brandPrimary, const Color(0xFFA9DEB7));
      expect(colors.brandStrong, const Color(0xFF075B46));
      expect(colors.onBrand, const Color(0xFF0B3B2C));
      expect(colors.brandTint, const Color(0xFFDBF1DF));
      expect(colors.heroStart, const Color(0xFFDDF3E2));
      expect(colors.heroEnd, const Color(0xFFB7E5C4));
      expect(colors.onHero, const Color(0xFF0B3B2C));
      expect(colors.accentHarvest, const Color(0xFFD97706));
      expect(colors.accentInfo, const Color(0xFF0284C7));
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
    },
  );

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

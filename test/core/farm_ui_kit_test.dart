import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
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
      expect(colors.glassSurface, const Color(0xB8FFFFFF));
      expect(colors.glassBorder, const Color(0xFFD6E6DA));
      expect(colors.glassHighlight, const Color(0x66FFFFFF));
      expect(colors.glassGlow, const Color(0x332F7D5B));
      expect(colors.backgroundScrim, const Color(0xA6F3F6F2));
      expect(colors.ambientGlowPrimary, const Color(0x262F7D5B));
      expect(colors.ambientGlowSecondary, const Color(0x1A176F96));
      expect(colors.heroStart, const Color(0xFF2F7D5B));
      expect(colors.heroEnd, const Color(0xFF33805D));
      expect(colors.onHero, const Color(0xFFFFFFFF));
      expect(colors.accentHarvest, const Color(0xFF9A5A08));
      expect(colors.accentHarvestTint, const Color(0xFFFBEFD9));
      expect(colors.accentInfo, const Color(0xFF176F96));
      expect(colors.accentInfoTint, const Color(0xFFE1F1F7));
      expect(colors.notificationRed, const Color(0xFFB3261E));
      expect(colors.matteCardSurface, const Color(0xFFFBFCFA));
      expect(
        colors.copyWith(brandPrimary: Colors.black).brandPrimary,
        Colors.black,
      );
      expect(
        colors.copyWith(brandStrong: Colors.black).brandStrong,
        Colors.black,
      );
      expect(colors.copyWith(glassGlow: Colors.black).glassGlow, Colors.black);
      expect(
        colors.copyWith(matteCardSurface: Colors.black).matteCardSurface,
        Colors.black,
      );
      expect(
        colors.copyWith(notificationRed: Colors.black).notificationRed,
        Colors.black,
      );
      expect(colors.lerp(colors, 0.5).bgPage, colors.bgPage);
      expect(colors.lerp(colors, 0.5).glassGlow, colors.glassGlow);
      expect(colors.lerp(colors, 0.5).notificationRed, colors.notificationRed);
      expect(
        colors.lerp(colors, 0.5).matteCardSurface,
        colors.matteCardSurface,
      );
      expect(
        colors.lerp(AppColors.dark, 0.5).matteCardSurface,
        Color.lerp(colors.matteCardSurface, dark.matteCardSurface, 0.5),
      );
      expect(colors.lerp(AppColors.dark, 0.5).onBrand, isNotNull);

      // Dark mode uses muted sage tokens and smoky translucent glass.
      expect(dark.bgPage, const Color(0xFF111713));
      expect(dark.bgSurface, const Color(0xFF171F1A));
      expect(dark.brandPrimary, const Color(0xFF5F9C7D));
      expect(dark.brandStrong, const Color(0xFF73A188));
      expect(dark.onBrand, const Color(0xFF08150E));
      expect(dark.glassSurface, const Color(0xB81A221D));
      expect(dark.glassBorder, const Color(0xFF41574A));
      expect(dark.glassHighlight, const Color(0x33FFFFFF));
      expect(dark.glassGlow, const Color(0x405F9C7D));
      expect(dark.backgroundScrim, const Color(0xB3111713));
      expect(dark.ambientGlowPrimary, const Color(0x335F9C7D));
      expect(dark.ambientGlowSecondary, const Color(0x267CAEBF));
      expect(dark.accentInfo, const Color(0xFF7CAEBF));
      expect(dark.accentInfoTint, const Color(0xFF1B2C33));
      expect(dark.notificationRed, const Color(0xFFCC3333));
      expect(dark.matteCardSurface, const Color(0xFF1A241E));
      expect(dark.heroStart, const Color(0xFF274B39));
      expect(dark.heroEnd, const Color(0xFF1F3B2E));
      expect(dark.onHero, const Color(0xFFE7EFE9));
    },
  );

  testWidgets('FarmFullBleedHero is compact translucent glass over paddy', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(360, 640));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: Scaffold(
          body: FarmAmbientBackground(
            child: SingleChildScrollView(
              child: FarmFullBleedHero(
                key: const Key('kit_hero'),
                icon: Icons.biotech_outlined,
                title: 'Scan a crop leaf',
                subtitle: 'Take a photo of a sick leaf. See what to do next.',
                topPadding: 84,
                action: FarmActionButton(
                  buttonKey: const Key('kit_hero_action'),
                  label: 'Scan a leaf',
                  icon: Icons.camera_alt_outlined,
                  height: 50,
                  onPressed: () {},
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final hero = find.byKey(const Key('kit_hero'));
    expect(hero, findsOneWidget);
    expect(tester.getSize(hero).width, 360);
    expect(tester.getSize(hero).height, lessThan(300));
    expect(tester.takeException(), isNull);

    final blur = tester.widget<BackdropFilter>(
      find.descendant(of: hero, matching: find.byType(BackdropFilter)),
    );
    expect(blur.filter.toString(), contains('blur'));
    final watermark = tester
        .widgetList<Image>(
          find.descendant(of: hero, matching: find.byType(Image)),
        )
        .map((image) => image.image)
        .whereType<AssetImage>()
        .map((image) => image.assetName);
    expect(watermark, contains('assets/farmer.png'));
    final heroGradient = tester
        .widgetList<DecoratedBox>(
          find.descendant(of: hero, matching: find.byType(DecoratedBox)),
        )
        .map((box) => box.decoration)
        .whereType<BoxDecoration>()
        .map((decoration) => decoration.gradient)
        .whereType<LinearGradient>()
        .single;
    expect(heroGradient.colors, hasLength(2));
    for (final color in heroGradient.colors) {
      expect(color.a, lessThan(1));
      expect(color.a, greaterThan(0.85));
    }
    final action = find.byKey(const Key('kit_hero_action'));
    expect(tester.getSize(action).height, greaterThanOrEqualTo(50));
  });

  testWidgets('FarmAmbientBackground paints paddy photo, scrim and glow', (
    tester,
  ) async {
    for (final (theme, colors) in [
      (AppTheme.light(), AppColors.light),
      (AppTheme.dark(), AppColors.dark),
    ]) {
      await tester.pumpWidget(
        MaterialApp(
          theme: theme,
          home: const FarmAmbientBackground(
            child: SizedBox(key: Key('ambient_canvas_child')),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final farm = find.byType(FarmAmbientBackground);
      expect(farm, findsOneWidget);
      expect(find.byKey(const Key('ambient_canvas_child')), findsOneWidget);
      expect(
        tester
            .widget<ColoredBox>(find.byKey(const Key('farm_ambient_base')))
            .color,
        colors.bgPage,
      );

      final background = tester.widget<Image>(
        find.byKey(const Key('farm_ambient_background_image')),
      );
      expect(background.image, isA<AssetImage>());
      expect((background.image as AssetImage).assetName, 'assets/image.png');
      expect(background.fit, BoxFit.cover);
      expect(
        tester
            .widget<ColoredBox>(find.byKey(const Key('farm_ambient_scrim')))
            .color,
        colors.backgroundScrim,
      );
      expect(background.semanticLabel, isNull);
      expect(
        find.ancestor(
          of: find.byKey(const Key('farm_ambient_background_image')),
          matching: find.byWidgetPredicate(
            (widget) => widget is IgnorePointer && widget.ignoring,
          ),
        ),
        findsWidgets,
      );

      final primary = find.byKey(const Key('farm_ambient_glow_primary'));
      final secondary = find.byKey(const Key('farm_ambient_glow_secondary'));
      expect(primary, findsOneWidget);
      expect(secondary, findsOneWidget);
      // Static halo layers are isolated so scrolling content does not repaint
      // the ambient gradients on every frame.
      expect(
        find.ancestor(of: primary, matching: find.byType(RepaintBoundary)),
        findsWidgets,
      );
      expect(
        find.ancestor(of: secondary, matching: find.byType(RepaintBoundary)),
        findsWidgets,
      );
      final primaryGradient =
          (tester.widget<DecoratedBox>(primary).decoration as BoxDecoration)
                  .gradient
              as RadialGradient;
      final secondaryGradient =
          (tester.widget<DecoratedBox>(secondary).decoration as BoxDecoration)
                  .gradient
              as RadialGradient;
      expect(primaryGradient.colors.first, colors.ambientGlowPrimary);
      expect(primaryGradient.colors.last.a, 0);
      expect(secondaryGradient.colors.first, colors.ambientGlowSecondary);
      expect(secondaryGradient.colors.last.a, 0);
      expect(
        find.descendant(of: farm, matching: find.byType(BackdropFilter)),
        findsNothing,
      );
    }
  });

  testWidgets('glass chrome has restrained blur, quiet sheen and glow', (
    tester,
  ) async {
    for (final (theme, colors) in [
      (AppTheme.light(), AppColors.light),
      (AppTheme.dark(), AppColors.dark),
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
      expect(tester.widget<FarmGlassSurface>(glassFinder).blur, 18);
      final sheen = find.descendant(
        of: glassFinder,
        matching: find.byType(Positioned),
      );
      expect(sheen, findsOneWidget);
      final shadows = tester
          .widgetList<DecoratedBox>(
            find.descendant(
              of: glassFinder,
              matching: find.byType(DecoratedBox),
            ),
          )
          .map((box) => box.decoration)
          .whereType<BoxDecoration>()
          .expand((decoration) => decoration.boxShadow ?? const <BoxShadow>[])
          .toList();
      expect(shadows, hasLength(2));
      expect(shadows.any((shadow) => shadow.color == colors.glassGlow), isTrue);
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
    final cardShadows = tester
        .widgetList<DecoratedBox>(
          find.descendant(of: cardFinder, matching: find.byType(DecoratedBox)),
        )
        .map((box) => box.decoration)
        .whereType<BoxDecoration>()
        .expand((decoration) => decoration.boxShadow ?? const <BoxShadow>[])
        .toList();
    expect(cardShadows, hasLength(2));
    expect(
      cardShadows.any((shadow) => shadow.color == AppColors.light.glassGlow),
      isTrue,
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

  testWidgets(
    'matte FarmCard paints its supplied token directly with no blur or glow',
    (tester) async {
      for (final (theme, colors) in [
        (AppTheme.light(), AppColors.light),
        (AppTheme.dark(), AppColors.dark),
      ]) {
        await tester.pumpWidget(
          MaterialApp(
            theme: theme,
            home: Scaffold(
              body: Center(
                child: SizedBox(
                  width: 320,
                  child: FarmCard(
                    key: const Key('matte_card'),
                    color: colors.matteCardSurface,
                    blur: 0,
                    glow: false,
                    child: const Text('Matte body'),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        final cardFinder = find.byKey(const Key('matte_card'));
        expect(
          find.descendant(
            of: cardFinder,
            matching: find.byType(BackdropFilter),
          ),
          findsNothing,
        );
        final inks = tester.widgetList<Ink>(
          find.descendant(of: cardFinder, matching: find.byType(Ink)),
        );
        expect(inks, isNotEmpty);
        final decoration = inks.first.decoration! as BoxDecoration;
        expect(decoration.color, colors.matteCardSurface);
        expect(decoration.gradient, isNull);
        final shadows = tester
            .widgetList<DecoratedBox>(
              find.descendant(
                of: cardFinder,
                matching: find.byType(DecoratedBox),
              ),
            )
            .map((box) => box.decoration)
            .whereType<BoxDecoration>()
            .expand((decoration) => decoration.boxShadow ?? const <BoxShadow>[])
            .toList();
        expect(shadows, isEmpty);
        expect(find.text('Matte body'), findsOneWidget);
        expect(tester.takeException(), isNull);
      }
    },
  );

  testWidgets(
    'FarmIconActionButton is a 48dp rounded icon button with tooltip',
    (tester) async {
      var taps = 0;
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(),
          home: Scaffold(
            body: Center(
              child: FarmIconActionButton(
                buttonKey: const Key('icon_action'),
                icon: Icons.shopping_bag_outlined,
                tooltip: 'Buy now',
                onPressed: () => taps++,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final finder = find.byKey(const Key('icon_action'));
      expect(tester.getSize(finder), const Size(48, 48));
      expect(find.byTooltip('Buy now'), findsOneWidget);
      final button = tester.widget<IconButton>(finder);
      expect(button.tooltip, 'Buy now');
      expect((button.icon as Icon).icon, Icons.shopping_bag_outlined);
      expect(
        button.style?.backgroundColor?.resolve({}),
        AppColors.light.brandPrimary,
      );
      expect(
        button.style?.foregroundColor?.resolve({}),
        AppColors.light.onBrand,
      );
      final shape = button.style?.shape?.resolve({}) as RoundedRectangleBorder;
      expect(shape.borderRadius, BorderRadius.circular(14));

      await tester.tap(finder);
      await tester.pumpAndSettle();
      expect(taps, 1);
      expect(tester.takeException(), isNull);

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(),
          home: const Scaffold(
            body: Center(
              child: FarmIconActionButton(
                buttonKey: Key('icon_action_disabled'),
                icon: Icons.shopping_bag_outlined,
                tooltip: 'Out of stock',
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final disabledFinder = find.byKey(const Key('icon_action_disabled'));
      expect(tester.getSize(disabledFinder), const Size(48, 48));
      final disabled = tester.widget<IconButton>(disabledFinder);
      expect(disabled.onPressed, isNull);
      expect(disabled.tooltip, 'Out of stock');
      expect(
        disabled.style?.backgroundColor?.resolve({WidgetState.disabled}),
        AppColors.light.borderSubtle,
      );
    },
  );

  testWidgets(
    'FarmOrderIdBlock shows the full wrapping ID and copies it with a snackbar',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(360, 640));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final calls = <MethodCall>[];
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
        calls.add(call);
        return null;
      });
      addTearDown(
        () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
      );

      const longId =
          'ORD-20261224-ABCDEF0123456789-9F8E7D6C5B4A3210-EXTRA-LONG-SUFFIX';
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(),
          home: Scaffold(
            body: Padding(
              padding: const EdgeInsets.all(16),
              child: Align(
                alignment: Alignment.topLeft,
                child: FarmOrderIdBlock(
                  orderId: longId,
                  copyButtonKey: const Key('copy_order_id_kit'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      expect(find.text('Order ID'), findsOneWidget);
      final idFinder = find.text(longId);
      expect(idFinder, findsOneWidget);
      final heading = tester.widget<Text>(find.text('Order ID'));
      expect(heading.style?.fontSize, 10);
      expect(heading.style?.fontWeight, FontWeight.w600);
      final text = tester.widget<Text>(idFinder);
      expect(text.maxLines, isNull);
      expect(text.overflow, TextOverflow.visible);
      expect(text.softWrap, isTrue);
      final style = text.style!;
      expect(style.fontSize, 12.5);
      expect(style.fontWeight, FontWeight.w600);
      expect(style.color, AppColors.light.textMain);
      expect(style.fontFeatures, contains(const FontFeature.tabularFigures()));
      expect(tester.getSize(idFinder).height, greaterThan(20));

      final copyFinder = find.byKey(const Key('copy_order_id_kit'));
      expect(tester.getSize(copyFinder), const Size(44, 44));
      expect(find.byTooltip('Copy order ID'), findsOneWidget);
      await tester.tap(copyFinder);
      await tester.pumpAndSettle();

      final setCalls = calls.where(
        (call) => call.method == 'Clipboard.setData',
      );
      expect(setCalls, hasLength(1));
      expect((setCalls.single.arguments as Map)['text'], longId);
      expect(find.text('Order ID copied'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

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

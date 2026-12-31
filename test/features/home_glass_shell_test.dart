import 'dart:io';

import 'package:appwrite/models.dart' as models;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:taung_thu_meit_swe/core/i18n/locale_controller.dart';
import 'package:taung_thu_meit_swe/core/models/weather_snapshot.dart';
import 'package:taung_thu_meit_swe/core/services/backend/announcements_repository.dart';
import 'package:taung_thu_meit_swe/core/services/backend/public_api_models.dart';
import 'package:taung_thu_meit_swe/core/services/disease/disease_data_service.dart';
import 'package:taung_thu_meit_swe/core/services/shops/shop_catalog.dart';
import 'package:taung_thu_meit_swe/core/services/weather/weather_provider.dart';
import 'package:taung_thu_meit_swe/core/theme/app_theme.dart';
import 'package:taung_thu_meit_swe/core/widgets/farm_ui_kit.dart';
import 'package:taung_thu_meit_swe/features/home/home_screen.dart';
import 'package:taung_thu_meit_swe/features/market/market_repository.dart';
import 'package:taung_thu_meit_swe/features/market/market_screen.dart';
import 'package:taung_thu_meit_swe/features/observations/observations_controller.dart';
import 'package:taung_thu_meit_swe/l10n/app_localizations.dart';

class _EmptyMarket implements MarketRepository {
  @override
  bool owns(models.Row row) => false;

  @override
  Future<List<models.Row>> list() async => const [];

  @override
  Future<MarketPage> listPage({String? cursor, int limit = 12}) async =>
      const MarketPage(rows: [], hasMore: false, nextCursor: null);

  @override
  Future<Uint8List> photo(String id) => throw UnimplementedError();

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

ShopCatalog _catalog() {
  return ShopCatalog(
    products: [
      Product(
        id: 'p1',
        name: 'Fungicide Plus',
        category: 'မှိုသတ်ဆေး',
        price: 12000,
        stock: 4,
        unit: 'bottle',
        shopId: 's-taungoo',
      ),
      Product(
        id: 'p2',
        name: 'Urea Fertilizer',
        category: 'ဓာတ်မြေဩဇာ',
        price: 25000,
        stock: 6,
        unit: 'bag',
        shopId: 's-mandalaya',
      ),
    ],
    shops: [
      Shop(
        id: 's-taungoo',
        name: 'Taungoo Agro',
        township: 'Taungoo Township',
        lat: 18.9435,
        lng: 96.4340,
        status: 'verified',
      ),
      Shop(
        id: 's-mandalaya',
        name: 'Mandalay Agro',
        township: 'Mandalay',
        lat: 21.9588,
        lng: 96.0891,
        status: 'verified',
      ),
    ],
  );
}

final _hotWeather = WeatherSnapshot(
  temperatureCelsius: 35,
  weatherCode: 0,
  fetchedAt: DateTime.utc(2026, 12, 23),
  rainChancePercent: 10,
);

Future<void> _pumpShell(
  WidgetTester tester, {
  String locale = 'en',
  Brightness brightness = Brightness.light,
  Size size = const Size(360, 800),
  double statusBarTop = 0,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  if (statusBarTop > 0) {
    tester.view.padding = FakeViewPadding(top: statusBarTop);
    addTearDown(tester.view.resetPadding);
  }
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.binding.setSurfaceSize(size);
  addTearDown(() => tester.binding.setSurfaceSize(null));
  SharedPreferences.setMockInitialValues({
    'app_locale_code': locale,
    'farm_location_onboarding_done_v1': true,
    'farm_location_is_gps_v1': true,
    'farm_location_region_id_v1': 'bago',
    'farm_location_town_id_v1': 'taungoo',
    'farm_location_lat_v1': 18.942134,
    'farm_location_lng_v1': 96.4378,
  });
  final prefs = await SharedPreferences.getInstance();
  final catalog = _catalog();
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        userObservationsStreamProvider.overrideWith((_) => Stream.value([])),
        shopCatalogProvider.overrideWith((ref) async => catalog),
        currentWeatherProvider.overrideWith((ref) async => _hotWeather),
        announcementsProvider.overrideWith(
          (ref) async => const <Announcement>[],
        ),
        marketProvider.overrideWithValue(_EmptyMarket()),
      ],
      child: MaterialApp(
        theme: brightness == Brightness.dark
            ? AppTheme.dark(languageCode: locale)
            : AppTheme.light(languageCode: locale),
        locale: Locale(locale),
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        home: const HomeScreen(),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _safeTap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

Finder _shopsScrollable() {
  return find
      .descendant(
        of: find.byType(CustomScrollView),
        matching: find.byType(Scrollable),
      )
      .first;
}

Future<ByteData> _fontBytes(String path) =>
    Future.value(ByteData.sublistView(File(path).readAsBytesSync()));

Future<void> _loadBundledFonts() async {
  final noto = FontLoader('NotoSans');
  for (final name in ['Regular', 'Medium', 'SemiBold', 'Bold']) {
    noto.addFont(_fontBytes('assets/fonts/NotoSans-$name.ttf'));
  }
  await noto.load();
  final myanmar = FontLoader('NotoSansMyanmar');
  for (final name in ['Regular', 'Medium', 'SemiBold', 'Bold']) {
    myanmar.addFont(_fontBytes('assets/fonts/NotoSansMyanmar-$name.ttf'));
  }
  await myanmar.load();
}

void main() {
  setUpAll(_loadBundledFonts);

  for (final locale in ['en', 'my']) {
    testWidgets('Home title clears language and settings controls ($locale)', (
      tester,
    ) async {
      await _pumpShell(tester, locale: locale);
      expect(tester.takeException(), isNull);

      final title = find.byKey(const Key('home_app_title'));
      final logo = find.byKey(const Key('home_brand_logo'));
      final medallion = find.byKey(const Key('home_brand_medallion'));
      final toggle = find.byKey(const Key('locale_toggle_button'));
      final settings = find.byKey(const Key('settings_button'));
      final topBar = find.byKey(const Key('home_top_bar'));
      expect(title, findsOneWidget);
      expect(logo, findsOneWidget);
      expect(medallion, findsOneWidget);
      expect(toggle, findsOneWidget);
      expect(settings, findsOneWidget);
      expect(topBar, findsOneWidget);
      expect(find.text('Taung Thu Mate Swe'), findsOneWidget);
      expect(tester.widget(topBar), isA<FarmGlassSurface>());
      expect(tester.widget<FarmGlassSurface>(topBar).blur, 14);

      final logoImage = tester.widget<Image>(logo);
      expect(logoImage.image, isA<AssetImage>());
      expect((logoImage.image as AssetImage).assetName, 'assets/farmer.png');
      final barRect = tester.getRect(topBar);
      final logoRect = tester.getRect(logo);
      final titleRect = tester.getRect(title);
      final toggleRect = tester.getRect(toggle);
      final settingsRect = tester.getRect(settings);
      expect(logoRect.width, greaterThan(20));
      expect(logoRect.height, greaterThan(20));
      expect(logoRect.left, greaterThanOrEqualTo(barRect.left));
      expect(logoRect.right, lessThanOrEqualTo(titleRect.left));
      expect(titleRect.left, greaterThanOrEqualTo(barRect.left));
      expect(titleRect.right, lessThanOrEqualTo(toggleRect.left));
      expect(toggleRect.right, lessThanOrEqualTo(settingsRect.left));
      expect(settingsRect.right, lessThanOrEqualTo(barRect.right));
      expect(toggleRect.height, greaterThanOrEqualTo(44));
      expect(settingsRect.height, greaterThanOrEqualTo(44));

      final heroRect = tester.getRect(
        find.byKey(const Key('home_disease_hero')),
      );
      // The hero is full-bleed from the top edge and passes behind the
      // floating top bar; only its content clears the bar.
      expect(heroRect.top, 0);
      expect(heroRect.left, 0);
      expect(heroRect.right, 360);
      expect(heroRect.top, lessThan(barRect.top));
      expect(heroRect.bottom, greaterThan(barRect.bottom));
      expect(
        tester.getRect(find.byKey(const Key('disease_scan_button'))).top,
        greaterThan(barRect.bottom),
      );

      expect(
        tester.widget(find.byKey(const Key('home_today_card'))),
        isA<FarmGlassSurface>(),
      );
      for (final key in [
        'quick_buy_inputs_button',
        'quick_sell_produce_button',
        'quick_records_button',
      ]) {
        expect(tester.widget(find.byKey(Key(key))), isA<FarmGlassSurface>());
      }
    });
  }

  for (final locale in ['en', 'my']) {
    testWidgets(
      'Home aligns top bar, Today gutters, and quick actions ($locale)',
      (tester) async {
        await _pumpShell(tester, locale: locale);
        expect(tester.takeException(), isNull);

        // Top bar controls share one vertical centerline.
        final bar = tester.getRect(find.byKey(const Key('home_top_bar')));
        final barCenter = bar.center.dy;
        for (final key in [
          'home_brand_medallion',
          'home_app_title',
          'locale_toggle_button',
          'settings_button',
        ]) {
          final rect = tester.getRect(find.byKey(Key(key)));
          expect(
            rect.center.dy,
            closeTo(barCenter, 1.0),
            reason: '$key is vertically centered in the top bar',
          );
        }

        // Today header and body share the same 16px inner gutter inside the
        // 1px FarmGlassSurface border.
        final today = tester.getRect(find.byKey(const Key('home_today_card')));
        final innerLeft = today.left + 17;
        final innerRight = today.right - 17;

        final changeLocation = tester.getRect(
          find.byKey(const Key('weather_change_location_link')),
        );
        expect(changeLocation.right, closeTo(innerRight, 0.6));
        expect(changeLocation.height, greaterThanOrEqualTo(44));

        final tipsHeading = tester.getRect(
          find.byKey(const Key('weather_tips_heading')),
        );
        expect(tipsHeading.left, closeTo(innerLeft, 0.6));

        // Quick actions moved out of the Today card into their own row while
        // keeping the same outer 16px page gutter as the Today card.
        final buy = tester.getRect(
          find.byKey(const Key('quick_buy_inputs_button')),
        );
        final sell = tester.getRect(
          find.byKey(const Key('quick_sell_produce_button')),
        );
        final records = tester.getRect(
          find.byKey(const Key('quick_records_button')),
        );
        for (final rect in [buy, sell, records]) {
          expect(rect.top, closeTo(buy.top, 0.6));
          expect(rect.height, closeTo(buy.height, 0.6));
          expect(rect.width, closeTo(buy.width, 0.6));
          expect(rect.height, greaterThanOrEqualTo(44));
          expect(tester.takeException(), isNull);
        }
        expect(buy.left, closeTo(today.left, 0.6));
        expect(records.right, closeTo(today.right, 0.6));

        // Quick action icons share one top baseline and stay centered in
        // their cards even when labels wrap to a different number of lines.
        final cards = [
          find.byKey(const Key('quick_buy_inputs_button')),
          find.byKey(const Key('quick_sell_produce_button')),
          find.byKey(const Key('quick_records_button')),
        ];
        final cardRects = [for (final card in cards) tester.getRect(card)];
        final iconRects = [
          for (final card in cards)
            tester.getRect(
              find.descendant(of: card, matching: find.byType(FarmIconBadge)),
            ),
        ];
        final labelRects = [
          for (final card in cards)
            tester.getRect(
              find.descendant(of: card, matching: find.byType(Text)),
            ),
        ];
        for (var i = 0; i < cards.length; i++) {
          expect(iconRects[i].top, closeTo(iconRects.first.top, 0.6));
          expect(
            iconRects[i].center.dy,
            closeTo(iconRects.first.center.dy, 0.6),
          );
          expect(iconRects[i].center.dx, closeTo(cardRects[i].center.dx, 0.6));

          // Bundled EN and MY labels fit on one line at 360dp, share the same
          // baseline, and stay centered with balanced vertical padding.
          expect(labelRects[i].height, lessThan(20));
          expect(labelRects[i].height, closeTo(labelRects.first.height, 0.6));
          expect(labelRects[i].top, closeTo(labelRects.first.top, 0.6));
          expect(labelRects[i].center.dx, closeTo(cardRects[i].center.dx, 0.6));
          expect(
            iconRects[i].top - cardRects[i].top,
            closeTo(cardRects[i].bottom - labelRects[i].bottom, 1.0),
          );
        }
      },
    );
  }

  testWidgets(
    'Home orders hero, announcement shortcut, Today, quick actions and voice',
    (tester) async {
      await _pumpShell(tester, size: const Size(360, 1600));
      expect(tester.takeException(), isNull);

      final hero = find.byKey(const Key('home_disease_hero'));
      final shortcut = find.byKey(const Key('home_announcements_card'));
      final today = find.byKey(const Key('home_today_card'));
      final quick = find.byKey(const Key('quick_buy_inputs_button'));
      final voice = find.byKey(const Key('voice_talker_button'));
      expect(hero, findsOneWidget);
      expect(shortcut, findsOneWidget);
      expect(today, findsOneWidget);
      expect(quick, findsOneWidget);
      expect(voice, findsOneWidget);
      expect(tester.widget(shortcut), isA<FarmGlassSurface>());
      expect(tester.widget(today), isA<FarmGlassSurface>());
      expect(tester.widget(quick), isA<FarmGlassSurface>());
      expect(find.byKey(const Key('home_announcements_badge')), findsNothing);

      expect(
        tester.getTopLeft(hero).dy,
        lessThan(tester.getTopLeft(shortcut).dy),
      );
      expect(
        tester.getTopLeft(shortcut).dy,
        lessThan(tester.getTopLeft(today).dy),
      );
      expect(
        tester.getTopLeft(today).dy,
        lessThan(tester.getTopLeft(quick).dy),
      );
      expect(
        tester.getTopLeft(quick).dy,
        lessThan(tester.getTopLeft(voice).dy),
      );
      // The compact hero is paddy-backed with its own glass blur layer.
      expect(
        find.descendant(of: hero, matching: find.byType(BackdropFilter)),
        findsOneWidget,
      );
      expect(
        tester.getSize(hero).height,
        lessThan(300),
        reason: 'Home scan hero stays compact above the shortcut',
      );
    },
  );

  testWidgets(
    'Home top bar hides on scroll down and returns on scroll up/tab',
    (tester) async {
      await _pumpShell(tester);
      expect(tester.takeException(), isNull);

      final topBar = find.byKey(const Key('home_top_bar'));
      double topBarTop() => tester.getTopLeft(topBar).dy;
      expect(topBarTop(), greaterThanOrEqualTo(0));

      final scrollable = find.byType(ListView).first;
      await tester.drag(scrollable, const Offset(0, -20));
      await tester.pumpAndSettle();
      expect(topBarTop(), greaterThanOrEqualTo(0));

      await tester.drag(scrollable, const Offset(0, -360));
      await tester.pumpAndSettle();
      expect(topBarTop(), lessThan(0));

      await tester.drag(scrollable, const Offset(0, 160));
      await tester.pumpAndSettle();
      expect(topBarTop(), greaterThanOrEqualTo(0));

      await tester.drag(scrollable, const Offset(0, -360));
      await tester.pumpAndSettle();
      expect(topBarTop(), lessThan(0));

      final shopsIcon = find.descendant(
        of: find.byType(NavigationBar),
        matching: find.byIcon(Icons.storefront_outlined),
      );
      await tester.tap(shopsIcon);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.byKey(const Key('shops_app_bar')), findsOneWidget);
      // Tab content does not carry the Home top bar.
      expect(topBar, findsNothing);

      final homeIcon = find.descendant(
        of: find.byType(NavigationBar),
        matching: find.byIcon(Icons.home_outlined),
      );
      await tester.tap(homeIcon);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(topBar, findsOneWidget);
      expect(topBarTop(), greaterThanOrEqualTo(0));
    },
  );

  testWidgets(
    'Home hero is flush under the status bar and leaves no gap when the bar hides',
    (tester) async {
      await _pumpShell(tester, statusBarTop: 24);
      expect(tester.takeException(), isNull);

      final topBar = find.byKey(const Key('home_top_bar'));
      final hero = find.byKey(const Key('home_disease_hero'));
      final scanButton = find.byKey(const Key('disease_scan_button'));

      final barRect = tester.getRect(topBar);
      final heroRect = tester.getRect(hero);
      expect(heroRect.top, 0);
      expect(heroRect.left, 0);
      expect(heroRect.right, 360);
      expect(barRect.top, greaterThanOrEqualTo(24));
      expect(heroRect.top, lessThan(barRect.top));
      expect(heroRect.bottom, greaterThan(barRect.bottom));
      expect(tester.getRect(scanButton).top, greaterThan(barRect.bottom));

      final scrollable = find.byType(ListView).first;
      await tester.drag(scrollable, const Offset(0, -80));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      // The hidden bar slides fully above the top edge while scroll content
      // still covers the top edge, so no blank strip is exposed.
      expect(tester.getRect(topBar).bottom, lessThanOrEqualTo(0));
      final scrolledHero = tester.getRect(hero);
      expect(scrolledHero.top, lessThanOrEqualTo(0));
      expect(scrolledHero.bottom, greaterThan(0));
    },
  );

  testWidgets('Home status icons follow the hero behind the status bar', (
    tester,
  ) async {
    await _pumpShell(tester, statusBarTop: 24);
    expect(tester.takeException(), isNull);

    SystemUiOverlayStyle overlayStyle() {
      final region = tester.widget<AnnotatedRegion<SystemUiOverlayStyle>>(
        find
            .descendant(
              of: find.byType(HomeScreen),
              matching: find.byType(AnnotatedRegion<SystemUiOverlayStyle>),
            )
            .first,
      );
      return region.value;
    }

    // Light icons over the green hero, transparent status bar.
    expect(overlayStyle().statusBarIconBrightness, Brightness.light);
    expect(overlayStyle().statusBarColor, Colors.transparent);

    final scrollable = find.byType(ListView).first;
    await tester.drag(scrollable, const Offset(0, -420));
    await tester.pumpAndSettle();
    expect(overlayStyle().statusBarIconBrightness, Brightness.dark);

    await tester.drag(scrollable, const Offset(0, 460));
    await tester.pumpAndSettle();
    expect(overlayStyle().statusBarIconBrightness, Brightness.light);
  });

  testWidgets('Only Home shows the floating top bar; tabs have no AppBar', (
    tester,
  ) async {
    await _pumpShell(tester);
    expect(tester.takeException(), isNull);
    expect(find.byKey(const Key('home_top_bar')), findsOneWidget);
    expect(find.byType(AppBar), findsNothing);

    Future<void> tapDestination(IconData icon) async {
      await tester.tap(
        find.descendant(
          of: find.byType(NavigationBar),
          matching: find.byIcon(icon),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    }

    await tapDestination(Icons.storefront_outlined);
    expect(find.byKey(const Key('home_top_bar')), findsNothing);
    expect(find.byType(AppBar), findsNothing);
    final appBar = find.byKey(const Key('shops_app_bar'));
    expect(appBar, findsOneWidget);
    expect(find.byKey(const Key('shops_sticky_bar')), findsNothing);
    expect(find.byKey(const Key('shops_header_card')), findsNothing);
    expect(find.byKey(const Key('shops_weather_tip')), findsNothing);
    // The compact pinned glass command bar clears only the status bar, not the
    // hidden Home top bar, and keeps every control together.
    expect(tester.getTopLeft(appBar).dy, lessThan(68));
    for (final key in [
      'open_orders_button',
      'shops_mode_products',
      'shops_mode_shops',
      'shops_search_button',
      'shops_filters_button',
    ]) {
      expect(
        find.descendant(of: appBar, matching: find.byKey(Key(key))),
        findsOneWidget,
        reason: key,
      );
    }

    await tapDestination(Icons.shopping_basket_outlined);
    expect(find.byKey(const Key('home_top_bar')), findsNothing);
    expect(find.byType(AppBar), findsNothing);
    expect(find.byType(MarketScreen), findsOneWidget);

    await tapDestination(Icons.inventory_2_outlined);
    expect(find.byKey(const Key('home_top_bar')), findsNothing);
    expect(find.byType(AppBar), findsNothing);
    expect(find.byType(TabBar), findsOneWidget);

    await tapDestination(Icons.home_outlined);
    expect(find.byKey(const Key('home_top_bar')), findsOneWidget);
    expect(find.byType(AppBar), findsNothing);
  });

  testWidgets('Shops stays full-screen under the status bar', (tester) async {
    await _pumpShell(tester, statusBarTop: 24);
    expect(tester.takeException(), isNull);

    await tester.tap(
      find.descendant(
        of: find.byType(NavigationBar),
        matching: find.byIcon(Icons.storefront_outlined),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    final appBar = find.byKey(const Key('shops_app_bar'));
    expect(appBar, findsOneWidget);
    // The capsule floats 8px below the status-bar safe area while the ambient
    // canvas reaches the top edge without an opaque strip.
    expect(tester.getTopLeft(appBar).dy, 32);
  });

  testWidgets('Bottom navigation sits in a glass dock', (tester) async {
    await _pumpShell(tester);
    expect(tester.takeException(), isNull);

    final dock = find.byKey(const Key('farm_bottom_nav'));
    expect(dock, findsOneWidget);
    expect(tester.widget(dock), isA<FarmGlassSurface>());
    expect(tester.widget<FarmGlassSurface>(dock).blur, 16);
    expect(
      find.descendant(of: dock, matching: find.byType(NavigationBar)),
      findsOneWidget,
    );
    final nav = tester.widget<NavigationBar>(find.byType(NavigationBar));
    expect(nav.height, 68);
    expect(nav.backgroundColor, Colors.transparent);
    expect(find.byType(NavigationRail), findsNothing);
  });

  testWidgets('Desktop shell wraps NavigationRail in glass', (tester) async {
    await _pumpShell(tester, size: const Size(900, 800));
    expect(tester.takeException(), isNull);

    final rail = find.byType(NavigationRail);
    expect(rail, findsOneWidget);
    expect(find.byType(NavigationBar), findsNothing);
    final railPanel = find.byKey(const Key('farm_rail_nav'));
    expect(railPanel, findsOneWidget);
    expect(tester.widget(railPanel), isA<FarmGlassSurface>());
    expect(tester.widget<FarmGlassSurface>(railPanel).blur, 14);
    expect(find.descendant(of: railPanel, matching: rail), findsOneWidget);
    expect(find.byKey(const Key('home_top_bar')), findsOneWidget);
  });

  for (final brightness in Brightness.values) {
    for (final locale in ['en', 'my']) {
      testWidgets('Shops uses pocket glass command bar and matte cards '
          '(${brightness.name}, $locale)', (tester) async {
        await _pumpShell(tester, locale: locale, brightness: brightness);
        expect(tester.takeException(), isNull);

        await _safeTap(
          tester,
          find.byKey(const Key('quick_buy_inputs_button')),
        );
        expect(tester.takeException(), isNull);

        final appBar = find.byKey(const Key('shops_app_bar'));
        expect(appBar, findsOneWidget);
        expect(find.byKey(const Key('shops_sticky_bar')), findsNothing);
        expect(find.byKey(const Key('shops_header_card')), findsNothing);
        expect(find.byKey(const Key('shops_weather_tip')), findsNothing);
        expect(tester.widget(appBar), isA<FarmGlassSurface>());
        expect(tester.widget<FarmGlassSurface>(appBar).blur, 14);
        expect(tester.widget<FarmGlassSurface>(appBar).glow, isTrue);
        for (final key in [
          'open_orders_button',
          'shops_mode_products',
          'shops_mode_shops',
          'shops_search_button',
          'shops_filters_button',
        ]) {
          expect(
            find.descendant(of: appBar, matching: find.byKey(Key(key))),
            findsOneWidget,
            reason: key,
          );
        }
        expect(tester.getSize(appBar).height, lessThan(80));
        expect(
          find.descendant(of: appBar, matching: find.byType(TextField)),
          findsNothing,
        );
        await tester.tap(
          find.descendant(
            of: appBar,
            matching: find.byKey(const Key('shops_search_button')),
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(
          find.descendant(of: appBar, matching: find.byType(TextField)),
          findsOneWidget,
        );
        await tester.tap(
          find.descendant(
            of: appBar,
            matching: find.byKey(const Key('shops_search_close_button')),
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(
          find.descendant(of: appBar, matching: find.byType(TextField)),
          findsNothing,
        );
        expect(
          find.textContaining('Very hot — stock up on water'),
          findsNothing,
        );
        expect(find.text('Today’s farm tip'), findsNothing);
        expect(find.text("Today's farm tip"), findsNothing);
        expect(find.text('ယနေ့ လယ်ယာအကြံဉာဏ်'), findsNothing);
        expect(find.byKey(const Key('nearby_shops_strip')), findsNothing);

        final productCard = find.byKey(const Key('product_card_p1'));
        await tester.scrollUntilVisible(
          productCard,
          240,
          scrollable: _shopsScrollable(),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(tester.widget(productCard), isA<FarmCard>());
        expect(tester.widget<FarmCard>(productCard).blur, 0);
        expect(tester.widget<FarmCard>(productCard).glow, isFalse);
        expect(
          find.descendant(
            of: productCard,
            matching: find.byType(FarmGlassSurface),
          ),
          findsNothing,
        );
        expect(
          find.descendant(
            of: productCard,
            matching: find.byType(BackdropFilter),
          ),
          findsNothing,
        );
      });
    }
  }
}

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:taung_thu_meit_swe/core/i18n/locale_controller.dart';
import 'package:taung_thu_meit_swe/core/models/weather_snapshot.dart';
import 'package:taung_thu_meit_swe/core/services/backend/announcement_read_state.dart';
import 'package:taung_thu_meit_swe/core/services/backend/announcements_repository.dart';
import 'package:taung_thu_meit_swe/core/services/backend/public_api_models.dart';
import 'package:taung_thu_meit_swe/core/services/shops/nearby_shops_service.dart';
import 'package:taung_thu_meit_swe/core/services/shops/shop_catalog.dart';
import 'package:taung_thu_meit_swe/core/services/weather/weather_provider.dart';
import 'package:taung_thu_meit_swe/core/theme/app_theme.dart';
import 'package:taung_thu_meit_swe/core/widgets/farm_ui_kit.dart';
import 'package:taung_thu_meit_swe/features/announcements/announcements_screen.dart';
import 'package:taung_thu_meit_swe/features/home/home_screen.dart';
import 'package:taung_thu_meit_swe/features/news/news_feed_screen.dart';
import 'package:taung_thu_meit_swe/features/observations/observations_controller.dart';
import 'package:taung_thu_meit_swe/l10n/app_localizations.dart';

final _now = DateTime.now().toUtc();

Announcement _notice({
  required String id,
  required String title,
  required List<String> townships,
  Duration publishedAgo = const Duration(days: 1),
  Duration? expiresIn,
}) {
  final publishAt = _now.subtract(publishedAgo);
  return Announcement(
    id: id,
    title: title,
    body: 'Official guidance for local farms.',
    category: 'Alert',
    townships: townships,
    publishAt: publishAt,
    expiresAt: expiresIn == null ? null : publishAt.add(expiresIn),
  );
}

final _taungooAlert = _notice(
  id: 'a1',
  title: 'Paddy pest alert',
  townships: const ['Taungoo', 'တောင်ငူ'],
  publishedAgo: const Duration(days: 2),
);

final _taungooIrrigation = _notice(
  id: 'a2',
  title: 'Irrigation canal maintenance',
  townships: const ['Taungoo'],
  publishedAgo: const Duration(days: 1),
);

final _yangonNotice = _notice(
  id: 'a3',
  title: 'Yangon market notice',
  townships: const ['Yangon'],
  publishedAgo: const Duration(hours: 12),
);

final _futureTaungooNotice = _notice(
  id: 'a4',
  title: 'Future Taungoo notice',
  townships: const ['Taungoo'],
  publishedAgo: const Duration(days: -2),
);

final _expiredTaungooNotice = _notice(
  id: 'a5',
  title: 'Expired Taungoo notice',
  townships: const ['Taungoo'],
  publishedAgo: const Duration(days: 3),
  expiresIn: const Duration(days: 1),
);

Future<void> _pumpHome(
  WidgetTester tester, {
  String localeCode = 'en',
  List<Announcement> announcements = const [],
  List<String> readAnnouncementIds = const [],
}) async {
  tester.view.physicalSize = const Size(360, 800);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.binding.setSurfaceSize(const Size(360, 800));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  SharedPreferences.setMockInitialValues({
    'app_locale_code': localeCode,
    'farm_location_onboarding_done_v1': true,
    'farm_location_is_gps_v1': true,
    'farm_location_region_id_v1': 'bago',
    'farm_location_town_id_v1': 'taungoo',
    'farm_location_lat_v1': 18.942134,
    'farm_location_lng_v1': 96.4378,
    if (readAnnouncementIds.isNotEmpty)
      announcementReadIdsPrefsKey('local-guest'): readAnnouncementIds,
  });
  final prefs = await SharedPreferences.getInstance();
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        userObservationsStreamProvider.overrideWith((_) => Stream.value([])),
        shopCatalogProvider.overrideWith(
          (ref) async => const ShopCatalog(products: [], shops: []),
        ),
        nearbyShopsProvider.overrideWith(
          (ref) => const AsyncValue<List<NearbyShop>>.data([]),
        ),
        currentWeatherProvider.overrideWith(
          (ref) async => WeatherSnapshot(
            temperatureCelsius: 30,
            weatherCode: 1,
            fetchedAt: DateTime.utc(2026, 12, 27),
            rainChancePercent: 20,
          ),
        ),
        announcementsProvider.overrideWith((ref) async => announcements),
      ],
      child: MaterialApp(
        theme: AppTheme.light(languageCode: localeCode),
        locale: Locale(localeCode),
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        home: const HomeScreen(),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Finder _homeScrollable() => find.byType(Scrollable).first;

void main() {
  testWidgets(
    'Home shows an active local announcements badge and opens the hub on Announcements',
    (tester) async {
      await _pumpHome(
        tester,
        announcements: [
          _futureTaungooNotice,
          _expiredTaungooNotice,
          _taungooIrrigation,
          _taungooAlert,
          _yangonNotice,
        ],
      );
      expect(tester.takeException(), isNull);

      final card = find.byKey(const Key('home_announcements_card'));
      expect(card, findsOneWidget);
      expect(tester.widget(card), isA<FarmGlassSurface>());
      expect(find.text('Announcements'), findsOneWidget);

      final badge = find.byKey(const Key('home_announcements_badge'));
      expect(badge, findsOneWidget);
      expect(
        find.descendant(of: badge, matching: find.text('2')),
        findsOneWidget,
      );

      final badgeBox = tester.widget<Container>(badge);
      final decoration = badgeBox.decoration! as BoxDecoration;
      expect(decoration.color, AppColors.light.notificationRed);
      final badgeText = tester.widget<Text>(
        find.descendant(of: badge, matching: find.byType(Text)),
      );
      expect(badgeText.style?.color, Colors.white);

      await tester.ensureVisible(card);
      await tester.pumpAndSettle();
      await tester.tap(card);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      expect(find.byType(NewsFeedScreen), findsOneWidget);
      expect(find.byKey(const Key('news_feed_screen')), findsOneWidget);
      expect(find.byKey(const Key('announcements_screen')), findsNothing);
      final tabBar = tester.widget<TabBar>(find.byType(TabBar));
      expect(tabBar.controller!.index, NewsFeedTab.announcements.index);
      expect(
        find.byKey(const Key('news_feed_announcements_list')),
        findsOneWidget,
      );
      expect(find.byKey(const Key('announcement_card_a1')), findsOneWidget);
      expect(find.byKey(const Key('announcement_card_a2')), findsOneWidget);
      expect(find.byKey(const Key('announcement_card_a3')), findsOneWidget);
      expect(find.byKey(const Key('announcement_card_a4')), findsNothing);
      expect(find.byKey(const Key('announcement_card_a5')), findsNothing);

      final announcementCard = tester.widget<FarmCard>(
        find.byKey(const Key('announcement_card_a1')),
      );
      expect(announcementCard.blur, 0);
      expect(announcementCard.glow, isFalse);
      final list = tester.widget<ListView>(
        find.byKey(const Key('news_feed_announcements_list')),
      );
      expect(list.scrollCacheExtent, const ScrollCacheExtent.pixels(600));
      expect(
        (list.childrenDelegate as SliverChildBuilderDelegate)
            .addAutomaticKeepAlives,
        isFalse,
      );

      final prefs = await SharedPreferences.getInstance();
      final readIds = prefs.getStringList(
        announcementReadIdsPrefsKey('local-guest'),
      );
      expect(readIds, isNotNull);
      expect(readIds, containsAll(['a1', 'a2', 'a3']));
      expect(readIds, isNot(contains('a4')));
      expect(readIds, isNot(contains('a5')));

      await tester.tap(find.byType(FarmBackButton));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.byKey(const Key('news_feed_screen')), findsNothing);
      expect(find.byKey(const Key('announcements_screen')), findsNothing);
      expect(find.byKey(const Key('home_announcements_card')), findsOneWidget);
      expect(find.byKey(const Key('home_announcements_badge')), findsNothing);
    },
  );

  testWidgets('Home badge counts only unread announcements', (tester) async {
    await _pumpHome(
      tester,
      announcements: [_taungooAlert, _taungooIrrigation],
      readAnnouncementIds: const ['a1'],
    );
    expect(tester.takeException(), isNull);

    final badge = find.byKey(const Key('home_announcements_badge'));
    expect(badge, findsOneWidget);
    expect(
      find.descendant(of: badge, matching: find.text('1')),
      findsOneWidget,
    );
  });

  testWidgets(
    'Home shortcut stays visible with badge hidden when no active local announcement matches',
    (tester) async {
      await _pumpHome(
        tester,
        announcements: [
          _yangonNotice,
          _futureTaungooNotice,
          _expiredTaungooNotice,
        ],
      );
      expect(tester.takeException(), isNull);

      expect(find.byKey(const Key('home_announcements_card')), findsOneWidget);
      expect(find.byKey(const Key('home_announcements_badge')), findsNothing);

      await tester.scrollUntilVisible(
        find.byKey(const Key('voice_talker_button')),
        240,
        scrollable: _homeScrollable(),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('voice_talker_button')), findsOneWidget);
    },
  );

  testWidgets('Home badge shows 99+ above 99 active announcements', (
    tester,
  ) async {
    final many = [
      for (var i = 0; i < 100; i++)
        Announcement(
          id: 'bulk-$i',
          title: 'Bulk notice $i',
          body: 'Body $i',
          townships: const ['Taungoo'],
          publishAt: _now.subtract(Duration(minutes: i + 1)),
        ),
    ];
    await _pumpHome(tester, announcements: many);
    expect(tester.takeException(), isNull);

    final badge = find.byKey(const Key('home_announcements_badge'));
    expect(badge, findsOneWidget);
    expect(
      find.descendant(of: badge, matching: find.text('99+')),
      findsOneWidget,
    );
  });

  testWidgets('Burmese Home shortcut and hub fit 360px without overflow', (
    tester,
  ) async {
    final burmese = Announcement(
      id: 'my-1',
      title: 'တောင်ငူဒေသ စပါးခင်းများတွင် ပိုးသတ်ဆေးအသုံးပြုရန် အရေးကြီးအသိပေးချက်',
      body: 'ယခုအပတ်အတွင်း စပါးခင်းများကို စစ်ဆေးပြီး ရောဂါလက္ခဏာများ တွေ့ရှိပါက နီးစပ်ရာလယ်ယာဆိုင်များတွင် အကြံဉာဏ်ရယူပါ။',
      category: 'အသိပေးချက်',
      townships: const ['တောင်ငူ'],
      publishAt: _now.subtract(const Duration(days: 1)),
    );
    await _pumpHome(
      tester,
      localeCode: 'my',
      announcements: [burmese, _taungooAlert],
    );
    expect(tester.takeException(), isNull);

    final card = find.byKey(const Key('home_announcements_card'));
    expect(card, findsOneWidget);
    expect(find.text('ကြေညာချက်များ'), findsOneWidget);
    final badge = find.byKey(const Key('home_announcements_badge'));
    expect(badge, findsOneWidget);
    expect(
      find.descendant(of: badge, matching: find.text('2')),
      findsOneWidget,
    );

    await tester.ensureVisible(card);
    await tester.pumpAndSettle();
    await tester.tap(card);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(
      find.byKey(const Key('news_feed_announcements_list')),
      findsOneWidget,
    );
    expect(find.textContaining('တောင်ငူဒေသ စပါးခင်းများတွင်'), findsOneWidget);
  });

  testWidgets('AnnouncementsScreen shows the empty state', (tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          announcementsProvider.overrideWith((ref) async => const []),
        ],
        child: MaterialApp(
          theme: AppTheme.light(languageCode: 'en'),
          locale: const Locale('en'),
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          home: const AnnouncementsScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.byKey(const Key('announcements_screen')), findsOneWidget);
    expect(find.text('Announcements'), findsOneWidget);
    expect(find.text('No announcements right now'), findsOneWidget);
    final tabBar = tester.widget<TabBar>(find.byType(TabBar));
    expect(tabBar.controller!.index, NewsFeedTab.announcements.index);
  });

  testWidgets('AnnouncementsScreen shows an error state with retry', (
    tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          announcementsProvider.overrideWith(
            (ref) async => throw StateError('offline'),
          ),
        ],
        child: MaterialApp(
          theme: AppTheme.light(languageCode: 'en'),
          locale: const Locale('en'),
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          home: const AnnouncementsScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text('Could not load announcements.'), findsOneWidget);
    await tester.tap(find.text('Try again'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text('Could not load announcements.'), findsOneWidget);
  });
}

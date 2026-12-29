import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:taung_thu_meit_swe/core/i18n/locale_controller.dart';
import 'package:taung_thu_meit_swe/core/models/weather_snapshot.dart';
import 'package:taung_thu_meit_swe/core/services/backend/announcements_repository.dart';
import 'package:taung_thu_meit_swe/core/services/backend/public_api_models.dart';
import 'package:taung_thu_meit_swe/core/services/shops/nearby_shops_service.dart';
import 'package:taung_thu_meit_swe/core/services/shops/shop_catalog.dart';
import 'package:taung_thu_meit_swe/core/services/weather/weather_provider.dart';
import 'package:taung_thu_meit_swe/core/theme/app_theme.dart';
import 'package:taung_thu_meit_swe/core/widgets/farm_ui_kit.dart';
import 'package:taung_thu_meit_swe/features/announcements/announcements_screen.dart';
import 'package:taung_thu_meit_swe/features/home/home_screen.dart';
import 'package:taung_thu_meit_swe/features/observations/observations_controller.dart';
import 'package:taung_thu_meit_swe/l10n/app_localizations.dart';

final _taungooAlert = Announcement(
  id: 'a1',
  title: 'Paddy pest alert',
  body: 'Inspect leaf tips across Taungoo fields this week.',
  category: 'Alert',
  townships: const ['Taungoo', 'တောင်ငူ'],
  publishAt: DateTime.utc(2026, 12, 26, 8),
);

final _taungooIrrigation = Announcement(
  id: 'a2',
  title: 'Irrigation canal maintenance',
  body: 'Water supply pauses on Friday morning for repairs.',
  townships: const ['Taungoo'],
  publishAt: DateTime.utc(2026, 12, 27, 8),
);

final _yangonNotice = Announcement(
  id: 'a3',
  title: 'Yangon market notice',
  body: 'Only for Yangon region.',
  townships: const ['Yangon'],
  publishAt: DateTime.utc(2026, 12, 27, 9),
);

Future<void> _pumpHome(
  WidgetTester tester, {
  String localeCode = 'en',
  List<Announcement> announcements = const [],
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

Future<void> _scrollTo(WidgetTester tester, Finder finder) async {
  await tester.scrollUntilVisible(finder, 200, scrollable: _homeScrollable());
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('Home previews matching announcements and opens the list', (
    tester,
  ) async {
    await _pumpHome(
      tester,
      announcements: [_taungooIrrigation, _taungooAlert, _yangonNotice],
    );
    expect(tester.takeException(), isNull);

    await _scrollTo(tester, find.byKey(const Key('home_announcements_card')));
    final card = find.byKey(const Key('home_announcements_card'));
    expect(card, findsOneWidget);
    expect(
      find.descendant(
        of: card,
        matching: find.text('Irrigation canal maintenance'),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(of: card, matching: find.text('2 notices')),
      findsOneWidget,
    );
    expect(find.text('Yangon market notice'), findsNothing);

    await tester.ensureVisible(card);
    await tester.pumpAndSettle();
    await tester.tap(card);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    expect(find.byKey(const Key('announcements_screen')), findsOneWidget);
    expect(find.text('Announcements'), findsOneWidget);
    expect(find.byKey(const Key('announcement_card_a1')), findsOneWidget);
    expect(find.byKey(const Key('announcement_card_a2')), findsOneWidget);

    final announcementCard = tester.widget<FarmCard>(
      find.byKey(const Key('announcement_card_a1')),
    );
    expect(announcementCard.blur, 0);
    expect(announcementCard.glow, isFalse);
    final list = tester.widget<ListView>(
      find.descendant(
        of: find.byKey(const Key('announcements_screen')),
        matching: find.byType(ListView),
      ),
    );
    expect(list.scrollCacheExtent, const ScrollCacheExtent.pixels(600));
    expect(
      (list.childrenDelegate as SliverChildBuilderDelegate)
          .addAutomaticKeepAlives,
      isFalse,
    );

    await tester.tap(find.byType(FarmBackButton));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.byKey(const Key('announcements_screen')), findsNothing);
    expect(find.byKey(const Key('home_announcements_card')), findsOneWidget);
  });

  testWidgets('Home hides the announcements card when none match the farm', (
    tester,
  ) async {
    await _pumpHome(tester, announcements: [_yangonNotice]);
    expect(tester.takeException(), isNull);

    await _scrollTo(tester, find.byKey(const Key('voice_talker_button')));
    expect(find.byKey(const Key('home_announcements_card')), findsNothing);
    expect(find.byKey(const Key('voice_talker_button')), findsOneWidget);
  });

  testWidgets('Burmese announcement preview fits 360px without overflow', (
    tester,
  ) async {
    final burmese = Announcement(
      id: 'my-1',
      title: 'တောင်ငူဒေသ စပါးခင်းများတွင် ပိုးသတ်ဆေးအသုံးပြုရန် အရေးကြီးအသိပေးချက်',
      body: 'ယခုအပတ်အတွင်း စပါးခင်းများကို စစ်ဆေးပြီး ရောဂါလက္ခဏာများ တွေ့ရှိပါက နီးစပ်ရာလယ်ယာဆိုင်များတွင် အကြံဉာဏ်ရယူပါ။',
      category: 'အသိပေးချက်',
      townships: const ['တောင်ငူ'],
      publishAt: DateTime.utc(2026, 12, 27, 8),
    );
    await _pumpHome(
      tester,
      localeCode: 'my',
      announcements: [burmese, _taungooAlert],
    );
    expect(tester.takeException(), isNull);

    await _scrollTo(tester, find.byKey(const Key('home_announcements_card')));
    expect(tester.takeException(), isNull);
    expect(find.byKey(const Key('home_announcements_card')), findsOneWidget);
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
    expect(find.text('Announcements'), findsOneWidget);
    expect(find.text('No announcements right now'), findsOneWidget);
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

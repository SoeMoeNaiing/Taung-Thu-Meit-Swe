import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taung_thu_meit_swe/core/services/backend/announcements_repository.dart';
import 'package:taung_thu_meit_swe/core/services/backend/news_repository.dart';
import 'package:taung_thu_meit_swe/core/services/backend/public_api_models.dart';
import 'package:taung_thu_meit_swe/core/services/disease/scan_history.dart';
import 'package:taung_thu_meit_swe/core/theme/app_theme.dart';
import 'package:taung_thu_meit_swe/core/widgets/farm_ui_kit.dart';
import 'package:taung_thu_meit_swe/features/news/news_feed_model.dart';
import 'package:taung_thu_meit_swe/features/news/news_feed_screen.dart';
import 'package:taung_thu_meit_swe/features/observations/observations_controller.dart';
import 'package:taung_thu_meit_swe/features/observations/observations_screen.dart';
import 'package:taung_thu_meit_swe/l10n/app_localizations.dart';

final _now = DateTime.now().toUtc();

NewsUpdate _news({
  required String id,
  required String title,
  String body = 'Field update for farmers.',
  String? category,
  List<String> townships = const [],
  String? sourceName,
  String? sourceUrl,
  Duration publishedAgo = const Duration(hours: 2),
  Duration? expiresIn,
}) {
  final publishAt = _now.subtract(publishedAgo);
  return NewsUpdate(
    id: id,
    title: title,
    body: body,
    category: category,
    townships: townships,
    sourceName: sourceName,
    sourceUrl: sourceUrl,
    publishAt: publishAt,
    expiresAt: expiresIn == null ? null : publishAt.add(expiresIn),
  );
}

Announcement _announcement({
  required String id,
  required String title,
  String body = 'Official guidance for local farms.',
  String? category,
  List<String> townships = const [],
  Duration publishedAgo = const Duration(hours: 1),
  Duration? expiresIn,
}) {
  final publishAt = _now.subtract(publishedAgo);
  return Announcement(
    id: id,
    title: title,
    body: body,
    category: category,
    townships: townships,
    publishAt: publishAt,
    expiresAt: expiresIn == null ? null : publishAt.add(expiresIn),
  );
}

final _newsOne = _news(
  id: 'news-1',
  title: 'Seed subsidy announced',
  category: 'Policy',
  townships: const ['Taungoo'],
  sourceName: 'Agri Dept',
  publishedAgo: const Duration(hours: 2),
);

final _newsTwo = _news(
  id: 'news-2',
  title: 'Rice price rises',
  category: 'Market',
  sourceUrl: 'https://example.com/market/rice',
  publishedAgo: const Duration(hours: 5),
);

final _expiredNews = _news(
  id: 'news-expired',
  title: 'Expired news update',
  publishedAgo: const Duration(days: 2),
  expiresIn: const Duration(hours: 1),
);

final _announcementOne = _announcement(
  id: 'ann-1',
  title: 'Paddy pest alert',
  category: 'Alert',
  townships: const ['Taungoo', 'တောင်ငူ'],
  publishedAgo: const Duration(hours: 1),
);

final _expiredAnnouncement = _announcement(
  id: 'ann-expired',
  title: 'Expired official notice',
  publishedAgo: const Duration(days: 3),
  expiresIn: const Duration(days: 1),
);

Future<void> _setPhoneSize(
  WidgetTester tester, {
  Size size = const Size(360, 1000),
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

Future<void> _pumpHub(
  WidgetTester tester, {
  String localeCode = 'en',
  List<NewsUpdate> news = const [],
  List<Announcement> announcements = const [],
  Future<List<NewsUpdate>> Function()? loadNews,
  Future<List<Announcement>> Function()? loadAnnouncements,
  Size size = const Size(360, 1000),
  NewsFeedTab initialTab = NewsFeedTab.latest,
}) async {
  await _setPhoneSize(tester, size: size);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        newsUpdatesProvider.overrideWith(
          (ref) => loadNews?.call() ?? Future.value(news),
        ),
        announcementsProvider.overrideWith(
          (ref) => loadAnnouncements?.call() ?? Future.value(announcements),
        ),
      ],
      child: MaterialApp(
        theme: AppTheme.light(languageCode: localeCode),
        locale: Locale(localeCode),
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        home: NewsFeedScreen(initialTab: initialTab),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _pumpRecords(
  WidgetTester tester, {
  String localeCode = 'en',
  Size size = const Size(360, 800),
}) async {
  await _setPhoneSize(tester, size: size);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        localScansProvider.overrideWith((_) async => const []),
        cloudScansProvider.overrideWith((_) async => const []),
        userObservationsStreamProvider.overrideWith((_) => Stream.value([])),
        newsUpdatesProvider.overrideWith((ref) async => [_newsOne]),
        announcementsProvider.overrideWith((ref) async => [_announcementOne]),
      ],
      child: MaterialApp(
        theme: AppTheme.light(languageCode: localeCode),
        locale: Locale(localeCode),
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        home: const ObservationsScreen(),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  test('Latest News keeps only recent active entries newest-first', () {
    final now = DateTime.utc(2026, 1, 10, 12);
    final tied = DateTime.utc(2026, 1, 8);
    final news = [
      NewsUpdate(
        id: 'n-new',
        title: 'Newest news',
        body: 'Body',
        publishAt: DateTime.utc(2026, 1, 9),
      ),
      NewsUpdate(id: 'n-tie-b', title: 'Tie B', body: 'Body', publishAt: tied),
      NewsUpdate(id: 'n-tie-a', title: 'Tie A', body: 'Body', publishAt: tied),
      NewsUpdate(
        id: 'n-future',
        title: 'Future',
        body: 'Body',
        publishAt: DateTime.utc(2026, 1, 12),
      ),
      NewsUpdate(
        id: 'n-expired',
        title: 'Expired',
        body: 'Body',
        publishAt: DateTime.utc(2026, 1, 4),
        expiresAt: DateTime.utc(2026, 1, 5),
      ),
      NewsUpdate(
        id: 'n-old',
        title: 'Old but not expired',
        body: 'Body',
        publishAt: DateTime.utc(2026, 1, 2),
      ),
      const NewsUpdate(id: 'n-undated', title: 'Undated', body: 'Body'),
    ];
    final announcements = [
      Announcement(
        id: 'a-tie',
        title: 'Tied announcement',
        body: 'Body',
        publishAt: tied,
      ),
      Announcement(
        id: 'a-new',
        title: 'Newest announcement',
        body: 'Body',
        publishAt: DateTime.utc(2026, 1, 9, 12),
      ),
      Announcement(
        id: 'a-future',
        title: 'Future notice',
        body: 'Body',
        publishAt: DateTime.utc(2026, 1, 11),
      ),
      Announcement(
        id: 'a-old',
        title: 'Old official notice',
        body: 'Body',
        publishAt: DateTime.utc(2026, 1, 1),
      ),
    ];

    final entries = buildLatestNewsFeed(
      news: news,
      announcements: announcements,
      now: now,
    );

    expect(entries.map((entry) => entry.cardKey).toList(), [
      'announcement_card_a-new',
      'news_card_n-new',
      'announcement_card_a-tie',
      'news_card_n-tie-a',
      'news_card_n-tie-b',
    ]);
    expect(entries.first.kind, NewsFeedKind.announcement);
    expect(entries.first.isAnnouncement, isTrue);
    expect(entries[1].kind, NewsFeedKind.news);
    expect(entries[1].isAnnouncement, isFalse);
  });

  test('Latest News caps the feed at 10 entries', () {
    final now = DateTime.utc(2026, 1, 10, 12);
    final announcements = [
      for (var i = 0; i < 12; i++)
        Announcement(
          id: 'a-$i',
          title: 'Notice $i',
          body: 'Body',
          publishAt: now.subtract(Duration(hours: i + 1)),
        ),
    ];

    final entries = buildLatestNewsFeed(
      news: const [],
      announcements: announcements,
      now: now,
    );

    expect(entries, hasLength(latestNewsMaxItems));
    expect(entries.first.cardKey, 'announcement_card_a-0');
    expect(entries.last.cardKey, 'announcement_card_a-9');
  });

  testWidgets(
    'Hub shows merged Latest and Announcements-only lists without a News tab',
    (tester) async {
      await _pumpHub(
        tester,
        news: [_newsOne, _newsTwo, _expiredNews],
        announcements: [_announcementOne, _expiredAnnouncement],
      );
      expect(tester.takeException(), isNull);

      expect(find.byKey(const Key('news_feed_screen')), findsOneWidget);
      final tabBarSurface = tester.widget<FarmGlassSurface>(
        find.byKey(const Key('news_feed_tab_bar')),
      );
      expect(tabBarSurface.blur, 12);
      expect(find.byKey(const Key('news_feed_tab_news')), findsNothing);
      for (final key in const [
        'news_feed_tab_latest',
        'news_feed_tab_announcements',
      ]) {
        final tabFinder = find.byKey(Key(key));
        expect(tabFinder, findsOneWidget);
        expect(tester.getSize(tabFinder).height, greaterThanOrEqualTo(44));
      }

      // Latest News merges both sources newest-first and hides inactive rows.
      expect(find.byKey(const Key('news_feed_latest_list')), findsOneWidget);
      final latestList = tester.widget<ListView>(
        find.byKey(const Key('news_feed_latest_list')),
      );
      expect(latestList.scrollCacheExtent, const ScrollCacheExtent.pixels(600));
      expect(
        (latestList.childrenDelegate as SliverChildBuilderDelegate)
            .addAutomaticKeepAlives,
        isFalse,
      );
      expect(find.byKey(const Key('announcement_card_ann-1')), findsOneWidget);
      expect(find.byKey(const Key('news_card_news-1')), findsOneWidget);
      expect(find.byKey(const Key('news_card_news-2')), findsOneWidget);
      expect(
        find.byKey(const Key('announcement_card_ann-expired')),
        findsNothing,
      );
      expect(find.byKey(const Key('news_card_news-expired')), findsNothing);
      final announcementTop = tester
          .getTopLeft(find.byKey(const Key('announcement_card_ann-1')))
          .dy;
      final newsOneTop = tester
          .getTopLeft(find.byKey(const Key('news_card_news-1')))
          .dy;
      final newsTwoTop = tester
          .getTopLeft(find.byKey(const Key('news_card_news-2')))
          .dy;
      expect(announcementTop, lessThan(newsOneTop));
      expect(newsOneTop, lessThan(newsTwoTop));

      final latestCard = tester.widget<FarmCard>(
        find.byKey(const Key('announcement_card_ann-1')),
      );
      expect(latestCard.blur, 0);
      expect(latestCard.glow, isFalse);
      expect(find.text('Policy'), findsOneWidget);
      expect(find.text('Agri Dept'), findsOneWidget);
      expect(find.text('Market'), findsOneWidget);
      expect(find.text('example.com'), findsOneWidget);
      expect(find.text('Taungoo'), findsWidgets);
      final newsCard = tester.widget<FarmCard>(
        find.byKey(const Key('news_card_news-1')),
      );
      expect(newsCard.blur, 0);
      expect(newsCard.glow, isFalse);

      // Announcements tab contains official notices only.
      await tester.tap(find.byKey(const Key('news_feed_tab_announcements')));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(
        find.byKey(const Key('news_feed_announcements_list')),
        findsOneWidget,
      );
      expect(find.byKey(const Key('announcement_card_ann-1')), findsOneWidget);
      expect(
        find.byKey(const Key('announcement_card_ann-expired')),
        findsNothing,
      );
      expect(find.byKey(const Key('news_card_news-1')), findsNothing);
      expect(find.text('Alert'), findsOneWidget);
      expect(find.text('တောင်ငူ'), findsOneWidget);
    },
  );

  testWidgets('Pull to refresh reloads both feeds on Latest News', (
    tester,
  ) async {
    var newsLoads = 0;
    var announcementLoads = 0;
    await _pumpHub(
      tester,
      loadNews: () async {
        newsLoads++;
        return [_newsOne];
      },
      loadAnnouncements: () async {
        announcementLoads++;
        return [_announcementOne];
      },
    );
    expect(newsLoads, 1);
    expect(announcementLoads, 1);

    await tester.fling(
      find.byKey(const Key('news_feed_latest_list')),
      const Offset(0, 400),
      1000,
    );
    await tester.pumpAndSettle();

    expect(newsLoads, 2);
    expect(announcementLoads, 2);
    expect(find.byKey(const Key('news_card_news-1')), findsOneWidget);
  });

  testWidgets('Hub shows independent empty states for each tab', (
    tester,
  ) async {
    await _pumpHub(tester);
    expect(tester.takeException(), isNull);
    expect(find.text('No recent updates'), findsOneWidget);

    await tester.tap(find.byKey(const Key('news_feed_tab_announcements')));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text('No announcements right now'), findsOneWidget);
  });

  testWidgets(
    'Latest hides stale active notices while Announcements keeps them',
    (tester) async {
      final stale = _announcement(
        id: 'ann-stale',
        title: 'Older active notice',
        publishedAgo: const Duration(days: 8),
        expiresIn: const Duration(days: 30),
      );
      await _pumpHub(tester, announcements: [stale]);
      expect(tester.takeException(), isNull);
      expect(find.text('No recent updates'), findsOneWidget);
      expect(
        find.byKey(const Key('announcement_card_ann-stale')),
        findsNothing,
      );

      await tester.tap(find.byKey(const Key('news_feed_tab_announcements')));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(
        find.byKey(const Key('announcement_card_ann-stale')),
        findsOneWidget,
      );
    },
  );

  testWidgets('Hub shows per-tab errors with retry', (tester) async {
    var newsLoads = 0;
    var announcementLoads = 0;
    await _pumpHub(
      tester,
      loadNews: () async {
        newsLoads++;
        throw StateError('offline');
      },
      loadAnnouncements: () async {
        announcementLoads++;
        throw StateError('offline');
      },
    );
    expect(tester.takeException(), isNull);
    expect(find.text('Could not load updates.'), findsOneWidget);
    await tester.tap(find.text('Try again'));
    await tester.pumpAndSettle();
    expect(newsLoads, greaterThanOrEqualTo(2));
    expect(announcementLoads, greaterThanOrEqualTo(2));
    expect(find.text('Could not load updates.'), findsOneWidget);

    await tester.tap(find.byKey(const Key('news_feed_tab_announcements')));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text('Could not load announcements.'), findsOneWidget);
    expect(find.text('Try again'), findsOneWidget);
  });

  testWidgets('Burmese hub fits 360px across all tabs without overflow', (
    tester,
  ) async {
    final burmeseNews = NewsUpdate(
      id: 'my-news',
      title: 'စပါးဈေးကွက်တွင် ယခုအပတ် ဈေးနှုန်းများ မြင့်တက်လာခြင်းနှင့် ပတ်သက်သော သတင်းအချက်အလက်',
      body: 'တောင်သူများအနေဖြင့် မိမိတို့၏ စပါးများကို သင့်တင့်သောဈေးနှုန်းဖြင့် ရောင်းချနိုင်ရန် ဈေးကွက်အခြေအနေကို ပုံမှန်စစ်ဆေးပါ။',
      category: 'ဈေးကွက်သတင်း',
      townships: const ['တောင်ငူ'],
      sourceName: 'စိုက်ပျိုးရေးသတင်းဌာန',
      publishAt: _now.subtract(const Duration(hours: 2)),
    );
    final burmeseAnnouncement = Announcement(
      id: 'my-ann',
      title: 'တောင်ငူဒေသ စပါးခင်းများတွင် ပိုးသတ်ဆေးအသုံးပြုရန် အရေးကြီးအသိပေးချက်',
      body: 'ယခုအပတ်အတွင်း စပါးခင်းများကို စစ်ဆေးပြီး ရောဂါလက္ခဏာများ တွေ့ရှိပါက နီးစပ်ရာလယ်ယာဆိုင်များတွင် အကြံဉာဏ်ရယူပါ။',
      category: 'အသိပေးချက်',
      townships: const ['တောင်ငူ'],
      publishAt: _now.subtract(const Duration(hours: 1)),
    );
    await _pumpHub(
      tester,
      localeCode: 'my',
      news: [burmeseNews],
      announcements: [burmeseAnnouncement],
      size: const Size(360, 800),
    );
    expect(tester.takeException(), isNull);
    expect(find.byKey(const Key('news_card_my-news')), findsOneWidget);
    expect(find.byKey(const Key('announcement_card_my-ann')), findsOneWidget);
    expect(find.textContaining('တောင်ငူဒေသ စပါးခင်းများတွင်'), findsOneWidget);

    await tester.tap(find.byKey(const Key('news_feed_tab_announcements')));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.byKey(const Key('announcement_card_my-ann')), findsOneWidget);
  });

  testWidgets('Records keeps its matte news teaser and opens each hub tab', (
    tester,
  ) async {
    await _pumpRecords(tester);
    expect(tester.takeException(), isNull);
    expect(find.text('Search records'), findsOneWidget);

    final teaser = find.byKey(const Key('records_news_teaser'));
    expect(teaser, findsOneWidget);
    final teaserCard = tester.widget<FarmCard>(teaser);
    expect(teaserCard.blur, 0);
    expect(teaserCard.glow, isFalse);
    expect(
      teaserCard.color,
      AppTheme.light(languageCode: 'en')
          .extension<AppColors>()!
          .matteCardSurface,
    );

    expect(find.byKey(const Key('records_news_button')), findsNothing);
    final actions = <(String, NewsFeedTab)>[
      ('records_latest_news_button', NewsFeedTab.latest),
      ('records_announcements_button', NewsFeedTab.announcements),
    ];
    for (final (key, _) in actions) {
      final action = find.byKey(Key(key));
      expect(action, findsOneWidget);
      final size = tester.getSize(action);
      expect(size.height, greaterThanOrEqualTo(48));
      expect(size.width, greaterThanOrEqualTo(44));
    }

    for (final (key, tab) in actions) {
      await tester.tap(find.byKey(Key(key)));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.byKey(const Key('news_feed_screen')), findsOneWidget);
      final tabBar = tester.widget<TabBar>(find.byType(TabBar));
      expect(tabBar.controller!.index, tab.index);
      expect(
        find.byKey(
          Key(switch (tab) {
            NewsFeedTab.latest => 'news_feed_latest_list',
            NewsFeedTab.announcements => 'news_feed_announcements_list',
          }),
        ),
        findsOneWidget,
      );
      await tester.tap(find.byType(FarmBackButton));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.byKey(const Key('news_feed_screen')), findsNothing);
      expect(find.byKey(const Key('records_news_teaser')), findsOneWidget);
    }
  });

  testWidgets('Burmese Records news teaser fits 360px without overflow', (
    tester,
  ) async {
    await _pumpRecords(tester, localeCode: 'my');
    expect(tester.takeException(), isNull);

    expect(find.byKey(const Key('records_news_teaser')), findsOneWidget);
    expect(find.byKey(const Key('records_news_button')), findsNothing);
    for (final key in const [
      'records_latest_news_button',
      'records_announcements_button',
    ]) {
      final action = find.byKey(Key(key));
      expect(action, findsOneWidget);
      expect(tester.getSize(action).height, greaterThanOrEqualTo(48));
    }
    await tester.tap(find.byKey(const Key('records_announcements_button')));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(
      find.byKey(const Key('news_feed_announcements_list')),
      findsOneWidget,
    );
  });

  testWidgets('openNewsFeed opens on the requested tab', (tester) async {
    await _setPhoneSize(tester, size: const Size(360, 800));
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          newsUpdatesProvider.overrideWith((ref) async => [_newsOne]),
          announcementsProvider.overrideWith((ref) async => [_announcementOne]),
        ],
        child: MaterialApp(
          theme: AppTheme.light(languageCode: 'en'),
          locale: const Locale('en'),
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          home: Builder(
            builder: (context) => Scaffold(
              body: Center(
                child: ElevatedButton(
                  key: const Key('open_news_hub'),
                  onPressed: () => openNewsFeed<void>(
                    context,
                    tab: NewsFeedTab.announcements,
                  ),
                  child: const Text('Open'),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.byKey(const Key('open_news_hub')));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.byKey(const Key('news_feed_screen')), findsOneWidget);
    expect(
      find.byKey(const Key('news_feed_announcements_list')),
      findsOneWidget,
    );
    expect(find.byKey(const Key('announcement_card_ann-1')), findsOneWidget);
  });
}

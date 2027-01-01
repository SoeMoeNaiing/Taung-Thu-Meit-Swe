import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/i18n/l10n_ext.dart';
import '../../core/services/backend/announcement_read_state.dart';
import '../../core/services/backend/announcements_repository.dart';
import '../../core/services/backend/news_repository.dart';
import '../../core/services/backend/public_api_models.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/farm_ui_kit.dart';
import 'news_feed_model.dart';

/// Tabs shared by the News & announcements hub.
enum NewsFeedTab { latest, news, announcements }

/// Opens the shared News & announcements hub on [tab].
Future<T?> openNewsFeed<T>(
  BuildContext context, {
  NewsFeedTab tab = NewsFeedTab.latest,
}) {
  return Navigator.of(context).push<T>(
    MaterialPageRoute<T>(builder: (_) => NewsFeedScreen(initialTab: tab)),
  );
}

/// Shared hub for Latest News (news + official notices), News and
/// Announcements. Uses matte list cards for smooth scrolling over the paddy
/// canvas and keeps per-tab loading, error and empty states.
class NewsFeedScreen extends StatefulWidget {
  const NewsFeedScreen({super.key, this.initialTab = NewsFeedTab.latest});

  final NewsFeedTab initialTab;

  @override
  State<NewsFeedScreen> createState() => _NewsFeedScreenState();
}

class _NewsFeedScreenState extends State<NewsFeedScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabController;
  late int _activeTabIndex;

  @override
  void initState() {
    super.initState();
    _activeTabIndex = widget.initialTab.index;
    _tabController = TabController(
      length: NewsFeedTab.values.length,
      initialIndex: widget.initialTab.index,
      vsync: this,
    );
    _tabController.addListener(_handleTabChanged);
  }

  void _handleTabChanged() {
    final next = _tabController.index;
    if (next == _activeTabIndex) return;
    if (!mounted) {
      _activeTabIndex = next;
      return;
    }
    setState(() => _activeTabIndex = next);
  }

  @override
  void dispose() {
    _tabController.removeListener(_handleTabChanged);
    _tabController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    return Scaffold(
      key: const Key('news_feed_screen'),
      appBar: AppBar(
        leading: Navigator.of(context).canPop() ? const FarmBackButton() : null,
        title: Text(
          context.tr('News & announcements', 'သတင်းနှင့် ကြေညာချက်များ'),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
      ),
      body: FarmAmbientBackground(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
              child: FarmGlassSurface(
                key: const Key('news_feed_tab_bar'),
                radius: 16,
                blur: 12,
                padding: const EdgeInsets.all(4),
                child: TabBar(
                  controller: _tabController,
                  indicatorSize: TabBarIndicatorSize.tab,
                  indicator: BoxDecoration(
                    color: colors.brandPrimary,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  labelColor: colors.onBrand,
                  unselectedLabelColor: colors.brandStrong,
                  labelStyle: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0,
                  ),
                  unselectedLabelStyle: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    letterSpacing: 0,
                  ),
                  overlayColor: WidgetStatePropertyAll(
                    colors.brandStrong.withValues(alpha: 0.06),
                  ),
                  dividerColor: Colors.transparent,
                  dividerHeight: 0,
                  labelPadding: const EdgeInsets.symmetric(horizontal: 4),
                  tabs: [
                    _feedTab(
                      key: const Key('news_feed_tab_latest'),
                      label: context.tr('Latest News', 'နောက်ဆုံးသတင်း'),
                    ),
                    _feedTab(
                      key: const Key('news_feed_tab_news'),
                      label: context.tr('News', 'သတင်း'),
                    ),
                    _feedTab(
                      key: const Key('news_feed_tab_announcements'),
                      label: context.tr('Announcements', 'ကြေညာချက်များ'),
                    ),
                  ],
                ),
              ),
            ),
            Expanded(
              child: TabBarView(
                key: const Key('news_feed_tab_view'),
                controller: _tabController,
                children: [
                  const _LatestNewsTab(),
                  const _NewsTab(),
                  _AnnouncementsTab(
                    isActive:
                        _activeTabIndex == NewsFeedTab.announcements.index,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _feedTab({required Key key, required String label}) {
    return Tab(
      key: key,
      height: 44,
      child: FittedBox(fit: BoxFit.scaleDown, child: Text(label, maxLines: 1)),
    );
  }
}

DateTime _publishSortDate(DateTime? publishAt) =>
    (publishAt ?? DateTime.fromMillisecondsSinceEpoch(0, isUtc: true)).toUtc();

List<NewsUpdate> _activeUpdates(List<NewsUpdate> items) {
  final now = DateTime.now().toUtc();
  final active = items
      .where((update) => update.isActiveAt(now))
      .toList(growable: false);
  active.sort(
    (a, b) =>
        _publishSortDate(b.publishAt).compareTo(_publishSortDate(a.publishAt)),
  );
  return active;
}

List<Announcement> _activeAnnouncements(List<Announcement> items) {
  final now = DateTime.now().toUtc();
  final active = items
      .where((announcement) => announcement.isActiveAt(now))
      .toList(growable: false);
  active.sort(
    (a, b) =>
        _publishSortDate(b.publishAt).compareTo(_publishSortDate(a.publishAt)),
  );
  return active;
}

Future<void> _refreshFeed(
  WidgetRef ref, {
  required bool news,
  required bool announcements,
}) async {
  if (news) ref.invalidate(newsUpdatesProvider);
  if (announcements) ref.invalidate(announcementsProvider);
  await Future.wait([
    if (news)
      ref.read(newsUpdatesProvider.future).then<void>((_) {}, onError: (_) {}),
    if (announcements)
      ref
          .read(announcementsProvider.future)
          .then<void>((_) {}, onError: (_) {}),
  ]);
}

class _LatestNewsTab extends ConsumerWidget {
  const _LatestNewsTab();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final newsAsync = ref.watch(newsUpdatesProvider);
    final announcementsAsync = ref.watch(announcementsProvider);
    final news = newsAsync.value ?? const [];
    final announcements = announcementsAsync.value ?? const [];
    final entries = buildLatestNewsFeed(
      news: news,
      announcements: announcements,
      now: DateTime.now().toUtc(),
    );
    Future<void> refresh() =>
        _refreshFeed(ref, news: true, announcements: true);

    if (entries.isNotEmpty) {
      return _FeedList(
        listKey: const Key('news_feed_latest_list'),
        entries: entries,
        onRefresh: refresh,
      );
    }
    if (newsAsync.isLoading || announcementsAsync.isLoading) {
      return const Center(child: CircularProgressIndicator());
    }
    if (newsAsync.hasError || announcementsAsync.hasError) {
      return _FeedStateView(
        icon: Icons.cloud_off_outlined,
        title: context.tr(
          'Could not load updates.',
          'အပ်ဒိတ်များကို မရယူနိုင်ပါ။',
        ),
        subtitle: context.tr(
          'Check your connection and try again.',
          'အင်တာနက် စစ်ဆေးပြီး ထပ်ကြိုးစားပါ။',
        ),
        actionLabel: context.tr('Try again', 'ထပ်စမ်းပါ'),
        onAction: refresh,
        onRefresh: refresh,
      );
    }
    return _FeedStateView(
      icon: Icons.newspaper_rounded,
      title: context.tr('No updates right now', 'လက်ရှိ အပ်ဒိတ်မရှိသေးပါ'),
      subtitle: context.tr(
        'News and official announcements will appear here.',
        'သတင်းနှင့် တရားဝင် ကြေညာချက်များကို ဤနေရာတွင် တွေ့နိုင်ပါသည်။',
      ),
      onRefresh: refresh,
    );
  }
}

class _NewsTab extends ConsumerWidget {
  const _NewsTab();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(newsUpdatesProvider);
    Future<void> refresh() =>
        _refreshFeed(ref, news: true, announcements: false);

    return async.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (_, _) => _FeedStateView(
        icon: Icons.cloud_off_outlined,
        title: context.tr('Could not load news.', 'သတင်းများကို မရယူနိုင်ပါ။'),
        subtitle: context.tr(
          'Check your connection and try again.',
          'အင်တာနက် စစ်ဆေးပြီး ထပ်ကြိုးစားပါ။',
        ),
        actionLabel: context.tr('Try again', 'ထပ်စမ်းပါ'),
        onAction: refresh,
        onRefresh: refresh,
      ),
      data: (items) {
        final active = _activeUpdates(items);
        if (active.isEmpty) {
          return _FeedStateView(
            icon: Icons.newspaper_outlined,
            title: context.tr('No news right now', 'လက်ရှိ သတင်းမရှိသေးပါ'),
            subtitle: context.tr(
              'Farm and market news will appear here.',
              'လယ်ယာနှင့် ဈေးကွက် သတင်းများကို ဤနေရာတွင် တွေ့နိုင်ပါသည်။',
            ),
            onRefresh: refresh,
          );
        }
        return _FeedList(
          listKey: const Key('news_feed_news_list'),
          entries: [for (final update in active) NewsFeedEntry.news(update)],
          onRefresh: refresh,
        );
      },
    );
  }
}

class _AnnouncementsTab extends ConsumerStatefulWidget {
  const _AnnouncementsTab({required this.isActive});

  final bool isActive;

  @override
  ConsumerState<_AnnouncementsTab> createState() => _AnnouncementsTabState();
}

class _AnnouncementsTabState extends ConsumerState<_AnnouncementsTab> {
  bool _markScheduled = false;

  void _scheduleMarkRead(List<Announcement> active) {
    if (!widget.isActive || _markScheduled) return;
    final ids = active
        .map((announcement) => announcement.id)
        .where((id) => id.isNotEmpty)
        .toList(growable: false);
    if (ids.isEmpty) return;
    _markScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      _markScheduled = false;
      if (!mounted || !widget.isActive) return;
      final existing = ref.read(announcementReadIdsProvider);
      if (ids.every(existing.contains)) return;
      try {
        await ref.read(announcementReadIdsProvider.notifier).markRead(ids);
      } catch (_) {
        // Best-effort read tracking must never break the announcements list.
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(announcementsProvider);
    final loaded = async.asData?.value;
    if (widget.isActive && loaded != null) {
      _scheduleMarkRead(_activeAnnouncements(loaded));
    }
    Future<void> refresh() =>
        _refreshFeed(ref, news: false, announcements: true);

    return async.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (_, _) => _FeedStateView(
        icon: Icons.cloud_off_outlined,
        title: context.tr(
          'Could not load announcements.',
          'ကြေညာချက်များကို မရယူနိုင်ပါ။',
        ),
        subtitle: context.tr(
          'Check your connection and try again.',
          'အင်တာနက် စစ်ဆေးပြီး ထပ်ကြိုးစားပါ။',
        ),
        actionLabel: context.tr('Try again', 'ထပ်စမ်းပါ'),
        onAction: refresh,
        onRefresh: refresh,
      ),
      data: (items) {
        final active = _activeAnnouncements(items);
        if (active.isEmpty) {
          return _FeedStateView(
            icon: Icons.campaign_outlined,
            title: context.tr(
              'No announcements right now',
              'လက်ရှိ ကြေညာချက် မရှိသေးပါ',
            ),
            subtitle: context.tr(
              'Official notices from the agriculture department will appear here.',
              'စိုက်ပျိုးရေးဌာန၏ တရားဝင် အသိပေးချက်များကို ဤနေရာတွင် တွေ့နိုင်ပါသည်။',
            ),
            onRefresh: refresh,
          );
        }
        return _FeedList(
          listKey: const Key('news_feed_announcements_list'),
          entries: [
            for (final announcement in active)
              NewsFeedEntry.announcement(announcement),
          ],
          onRefresh: refresh,
        );
      },
    );
  }
}

class _FeedList extends StatelessWidget {
  const _FeedList({
    required this.entries,
    required this.onRefresh,
    this.listKey,
  });

  final List<NewsFeedEntry> entries;
  final Future<void> Function() onRefresh;
  final Key? listKey;

  @override
  Widget build(BuildContext context) {
    return RefreshIndicator(
      onRefresh: onRefresh,
      child: ListView.separated(
        key: listKey,
        physics: const AlwaysScrollableScrollPhysics(),
        scrollCacheExtent: const ScrollCacheExtent.pixels(600),
        addAutomaticKeepAlives: false,
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
        itemCount: entries.length,
        separatorBuilder: (_, _) => const SizedBox(height: 16),
        itemBuilder: (context, index) => _FeedEntryCard(entry: entries[index]),
      ),
    );
  }
}

class _FeedStateView extends StatelessWidget {
  const _FeedStateView({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onRefresh,
    this.actionLabel,
    this.onAction,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final Future<void> Function() onRefresh;
  final String? actionLabel;
  final Future<void> Function()? onAction;

  @override
  Widget build(BuildContext context) {
    return RefreshIndicator(
      onRefresh: onRefresh,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(16),
        children: [
          const SizedBox(height: 32),
          FarmCard(
            padding: EdgeInsets.zero,
            child: FarmEmptyState(
              icon: icon,
              title: title,
              subtitle: subtitle,
              actionLabel: actionLabel,
              onAction: onAction,
            ),
          ),
        ],
      ),
    );
  }
}

class _FeedEntryCard extends StatelessWidget {
  const _FeedEntryCard({required this.entry});

  final NewsFeedEntry entry;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final publish = entry.publishAt?.toLocal();
    final dateLabel = publish == null
        ? null
        : MaterialLocalizations.of(context).formatMediumDate(publish);
    final category = (entry.category ?? '').trim();
    final source = _sourceLabel(entry);
    final isAnnouncement = entry.isAnnouncement;
    final accent = isAnnouncement ? colors.accentHarvest : colors.accentInfo;
    final accentTint = isAnnouncement
        ? colors.accentHarvestTint
        : colors.accentInfoTint;

    return FarmCard(
      key: Key(entry.cardKey),
      padding: const EdgeInsets.all(16),
      blur: 0,
      glow: false,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              FarmIconBadge(
                icon: isAnnouncement
                    ? Icons.campaign_outlined
                    : Icons.newspaper_rounded,
                size: 40,
                iconSize: 21,
                radius: 12,
                background: accentTint,
                foreground: accent,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      entry.title,
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        color: colors.textMain,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Wrap(
                      spacing: 8,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        if (category.isNotEmpty)
                          FarmPill(
                            label: category,
                            foreground: accent,
                            background: accentTint,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 9,
                              vertical: 4,
                            ),
                          ),
                        if (source != null)
                          FarmPill(
                            label: source,
                            icon: Icons.source_outlined,
                            foreground: colors.brandStrong,
                            background: colors.brandTint,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 9,
                              vertical: 4,
                            ),
                          ),
                        if (dateLabel != null)
                          Text(
                            dateLabel,
                            style: Theme.of(context).textTheme.labelSmall
                                ?.copyWith(color: colors.textMuted),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (entry.body.trim().isNotEmpty) ...[
            const SizedBox(height: 12),
            Text(
              entry.body.trim(),
              style: Theme.of(context).textTheme.bodyMedium
                  ?.copyWith(color: colors.textMain, height: 1.5),
            ),
          ],
          if (entry.townships.isNotEmpty) ...[
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final township in entry.townships)
                  FarmPill(
                    label: township,
                    icon: Icons.location_on_outlined,
                    foreground: colors.brandStrong,
                    background: colors.brandTint,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 5,
                    ),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  String? _sourceLabel(NewsFeedEntry entry) {
    final name = (entry.sourceName ?? '').trim();
    if (name.isNotEmpty) return name;
    final url = (entry.sourceUrl ?? '').trim();
    if (url.isEmpty) return null;
    final host = Uri.tryParse(url)?.host ?? '';
    return host.isEmpty ? url : host;
  }
}

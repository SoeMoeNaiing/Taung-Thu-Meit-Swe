import 'package:appwrite/models.dart' as models;
import 'package:appwrite/appwrite.dart' show AppwriteException;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:latlong2/latlong.dart';

import '../../core/i18n/l10n_ext.dart';
import '../../core/services/location/location_provider.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/farm_ui_kit.dart';
import 'market_map_screen.dart';
import 'market_repository.dart';
import 'seller_location.dart';

extension on BuildContext {
  String? marketLocation(Map<String, dynamic> data) => locationLabel(
    data,
    myanmar: Localizations.localeOf(this).languageCode == 'my',
  );

  String? accessIssue(Object? error) {
    if (error is MarketListingException) {
      return switch (error.code) {
        'rate_limited' => tr(
          'Too many listing changes in a short time. Please wait a moment and try again.',
          'ကြော်ငြာ ပြောင်းလဲမှုများ အလွန်များနေပါသည်။ ခဏစောင့်ပြီး ထပ်စမ်းပါ။',
        ),
        'queue_full' => tr(
          'Too many changes are waiting to sync. Connect to the internet and try again.',
          'အော့ဖ်လိုင်း ပြောင်းလဲမှုများ ပြည့်နေပါသည်။ အင်တာနက်ချိတ်ပြီး ထပ်စမ်းပါ။',
        ),
        _ => null,
      };
    }
    if (error is! AppwriteException) return null;
    return switch (error.type) {
      'user_auth_method_unsupported' => tr(
        'Market sign-in is disabled. Contact the administrator.',
        'ဈေးကွက်ဝင်ခွင့် ပိတ်ထားပါသည်။ စီမံသူထံ ဆက်သွယ်ပါ။',
      ),
      'user_count_exceeded' => tr(
        'The market has reached its user limit. Contact the administrator.',
        'သတ်မှတ်ထားသော အကောင့်အရေအတွက် ပြည့်နေပါသည်။ စီမံသူထံ ဆက်သွယ်ပါ။',
      ),
      _ => null,
    };
  }

  void message(String en, String my) =>
      ScaffoldMessenger.of(this)
          .showSnackBar(SnackBar(content: Text(tr(en, my))));
}

class MarketBanner extends StatelessWidget {
  const MarketBanner({
    super.key,
    required this.onTap,
    this.sell = false,
    this.compact = false,
  });
  final VoidCallback onTap;
  final bool sell;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final t = context.tr;
    final colors = context.appColors;
    if (compact) {
      return ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 236),
        child: FarmGlassSurface(
          tintColor: Color.lerp(colors.glassSurface, colors.leafMist50, 0.5)!,
          borderColor: colors.brandStrong.withValues(alpha: 0.20),
          radius: 20,
          blur: 12,
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          onTap: onTap,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              FarmIconBadge(
                icon: Icons.agriculture_rounded,
                size: 34,
                iconSize: 18,
                radius: 10,
                background: colors.accentHarvestTint,
                foreground: colors.accentHarvest,
              ),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  sell
                      ? t('Sell your harvest', 'သီးနှံရောင်းမည်')
                      : t('Farmers’ market', 'တောင်သူဈေးကွက်'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.titleSmall?.copyWith(
                    color: colors.textMain,
                    fontWeight: FontWeight.w700,
                    height: 1.15,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Container(
                width: 30,
                height: 30,
                decoration: BoxDecoration(
                  color: colors.brandPrimary,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(
                  sell ? Icons.add : Icons.arrow_forward,
                  color: colors.onBrand,
                  size: 18,
                ),
              ),
            ],
          ),
        ),
      );
    }

    return FarmGlassSurface(
      tintColor: colors.leafMist50.withValues(alpha: 0.78),
      borderColor: colors.brandStrong.withValues(alpha: 0.16),
      radius: FarmLayout.radiusHero,
      padding: const EdgeInsets.all(16),
      onTap: onTap,
      child: Row(
        children: [
          FarmIconBadge(
            icon: Icons.agriculture_rounded,
            size: 44,
            iconSize: 24,
            radius: 13,
            background: colors.accentHarvestTint,
            foreground: colors.accentHarvest,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  sell
                      ? t('Sell your harvest', 'သီးနှံရောင်းမည်')
                      : t('Farmers’ market', 'တောင်သူဈေးကွက်'),
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    color: colors.textMain,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  sell
                      ? '၁ တင်း = ၁၅ ပိဿာ'
                      : t(
                          'Browse crops or sell yours',
                          'သီးနှံများ ဝယ်ယူရန်၊ ရောင်းချရန်',
                        ),
                  style: Theme.of(context).textTheme.bodySmall
                      ?.copyWith(color: colors.textMuted),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: colors.brandPrimary,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(
              sell ? Icons.add : Icons.arrow_forward,
              color: colors.onBrand,
              size: 20,
            ),
          ),
        ],
      ),
    );
  }
}

final _photoProvider = FutureProvider.autoDispose.family<Uint8List, String>(
  (ref, id) => ref.watch(marketProvider).photo(id),
);

// ─── Paged market feed ───────────────────────────────────

class MarketFeedState {
  const MarketFeedState({
    this.rows = const <models.Row>[],
    this.hasMore = false,
    this.nextCursor,
    this.loadingMore = false,
    this.error,
  });

  final List<models.Row> rows;
  final bool hasMore;
  final String? nextCursor;
  final bool loadingMore;
  final Object? error;

  MarketFeedState copyWith({
    List<models.Row>? rows,
    bool? hasMore,
    String? nextCursor,
    bool clearCursor = false,
    bool? loadingMore,
    Object? error,
    bool clearError = false,
  }) {
    return MarketFeedState(
      rows: rows ?? this.rows,
      hasMore: hasMore ?? this.hasMore,
      nextCursor: clearCursor ? null : (nextCursor ?? this.nextCursor),
      loadingMore: loadingMore ?? this.loadingMore,
      error: clearError ? null : (error ?? this.error),
    );
  }
}

class MarketFeedController extends AsyncNotifier<MarketFeedState> {
  static const int _pageSize = 12;
  int _generation = 0;

  @override
  Future<MarketFeedState> build() async {
    final page = await ref.watch(marketProvider).listPage(limit: _pageSize);
    return MarketFeedState(
      rows: page.rows,
      hasMore: page.hasMore,
      nextCursor: page.nextCursor,
    );
  }

  /// Reloads from the first page while keeping old rows visible during the
  /// request, so pull-to-refresh doesn't blank the feed.
  Future<void> refresh() async {
    final gen = ++_generation;
    final previous = state.value;
    try {
      final page = await ref.read(marketProvider).listPage(limit: _pageSize);
      if (!ref.mounted || gen != _generation) return;
      state = AsyncData(
        MarketFeedState(
          rows: page.rows,
          hasMore: page.hasMore,
          nextCursor: page.nextCursor,
        ),
      );
    } catch (error, stack) {
      if (!ref.mounted || gen != _generation) return;
      if (previous == null || previous.rows.isEmpty) {
        state = AsyncError<MarketFeedState>(error, stack);
      } else {
        state = AsyncData(previous.copyWith(error: error, loadingMore: false));
      }
    }
  }

  Future<void> loadMore() async {
    final current = state.value;
    if (current == null || current.loadingMore || !current.hasMore) return;
    final gen = _generation;
    state = AsyncData(current.copyWith(loadingMore: true, clearError: true));
    try {
      final page = await ref
          .read(marketProvider)
          .listPage(cursor: current.nextCursor, limit: _pageSize);
      if (!ref.mounted || gen != _generation) return;
      final latest = state.value ?? current;
      final seen = {for (final row in latest.rows) row.$id};
      final merged = <models.Row>[
        ...latest.rows,
        ...page.rows.where((row) => seen.add(row.$id)),
      ];
      state = AsyncData(
        MarketFeedState(
          rows: merged,
          hasMore: page.hasMore,
          nextCursor: page.nextCursor,
        ),
      );
    } catch (error) {
      if (!ref.mounted || gen != _generation) return;
      final latest = state.value ?? current;
      state = AsyncData(latest.copyWith(loadingMore: false, error: error));
    }
  }
}

final marketFeedProvider =
    AsyncNotifierProvider.autoDispose<MarketFeedController, MarketFeedState>(
      MarketFeedController.new,
    );

// ─── Screens ─────────────────────────────────────────────

class MarketScreen extends ConsumerWidget {
  const MarketScreen({
    super.key,
    this.onlyMine = false,
    this.topInset = 0,
    this.bottomInset = 0,
  });
  final bool onlyMine;
  final double topInset;
  final double bottomInset;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (onlyMine) {
      return _MyListingsView(topInset: topInset, bottomInset: bottomInset);
    }
    return _MarketFeedView(topInset: topInset, bottomInset: bottomInset);
  }
}

class _MyListingsView extends ConsumerWidget {
  const _MyListingsView({this.topInset = 0, this.bottomInset = 0});
  final double topInset;
  final double bottomInset;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = context.tr;
    final listings = ref.watch(listingsProvider);
    final repo = ref.watch(marketProvider);
    final allRows = listings.value ?? const <models.Row>[];
    final rows = allRows.where(repo.owns).toList(growable: false);

    return RefreshIndicator(
      onRefresh: () async {
        ref.invalidate(listingsProvider);
        await ref
            .read(listingsProvider.future)
            .then<void>((_) {}, onError: (_) {});
      },
      child: ListView.builder(
        physics: const AlwaysScrollableScrollPhysics(),
        scrollCacheExtent: const ScrollCacheExtent.pixels(600),
        addAutomaticKeepAlives: false,
        padding: EdgeInsets.fromLTRB(16, 16 + topInset, 16, 32 + bottomInset),
        itemCount: 1 + rows.length,
        itemBuilder: (context, index) {
          if (index == 0) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  t(
                    'Your listings (${rows.length})',
                    'သင်တင်ထားသော သီးနှံများ (${rows.length})',
                  ),
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                const SizedBox(height: 10),
                if (listings.isLoading && !listings.hasValue)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 28),
                    child: Center(child: CircularProgressIndicator()),
                  )
                else if (listings.hasError)
                  _RetryCard(
                    message:
                        context.accessIssue(listings.error) ??
                        t(
                          'Couldn’t load listings. Retry',
                          'မရရှိပါ။ ထပ်ကြိုးစားပါ',
                        ),
                    onRetry: () => ref.invalidate(listingsProvider),
                  )
                else if (rows.isEmpty)
                  FarmCard(
                    padding: EdgeInsets.zero,
                    child: FarmEmptyState(
                      icon: Icons.agriculture_outlined,
                      title: t(
                        'You haven’t posted yet. Sell your harvest from Market.',
                        'ပို့စ်မတင်ရသေးပါ။ ဈေးကွက်တွင် သင့်သီးနှံကို ရောင်းရန် တင်နိုင်ပါသည်။',
                      ),
                    ),
                  ),
              ],
            );
          }
          final row = rows[index - 1];
          return Padding(
            padding: const EdgeInsets.only(bottom: 14),
            child: MarketListingCard(
              row: row,
              onChanged: () => ref.invalidate(listingsProvider),
            ),
          );
        },
      ),
    );
  }
}

class _MarketFeedView extends ConsumerStatefulWidget {
  const _MarketFeedView({this.topInset = 0, this.bottomInset = 0});
  final double topInset;
  final double bottomInset;

  @override
  ConsumerState<_MarketFeedView> createState() => _MarketFeedViewState();
}

class _MarketFeedViewState extends ConsumerState<_MarketFeedView> {
  final _scroll = ScrollController();

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_onScroll);
  }

  @override
  void dispose() {
    _scroll.removeListener(_onScroll);
    _scroll.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (!_scroll.hasClients) return;
    if (_scroll.position.extentAfter < 420) {
      ref.read(marketFeedProvider.notifier).loadMore();
    }
  }

  Future<void> _openSell() async {
    final saved = await Navigator.of(context)
        .push<bool>(MaterialPageRoute(builder: (_) => const SellScreen()));
    if (!mounted || saved != true) return;
    await ref.read(marketFeedProvider.notifier).refresh();
    if (mounted) context.message('Listing published', 'ရောင်းရန် တင်ပြီးပါပြီ');
  }

  static const double _wideBreakpoint = 720;
  static const double _sidePanelWidth = 296;

  EdgeInsets _listPadding({required bool wide}) {
    return EdgeInsets.fromLTRB(
      16,
      16 + widget.topInset,
      16 + (wide ? _sidePanelWidth + 16 : 0),
      32 + widget.bottomInset + (wide ? 0 : 84),
    );
  }

  Widget _withHarvestBanner(
    BuildContext context,
    Widget body, {
    required bool wide,
  }) {
    final banner = wide
        ? Positioned(
            top: widget.topInset + 16,
            right: 16,
            width: _sidePanelWidth,
            child: MarketBanner(sell: true, onTap: _openSell),
          )
        : Positioned(
            right: 16,
            bottom:
                widget.bottomInset +
                8 +
                (widget.bottomInset == 0
                    ? MediaQuery.paddingOf(context).bottom
                    : 0),
            child: MarketBanner(sell: true, compact: true, onTap: _openSell),
          );

    return Stack(
      children: [
        Positioned.fill(child: body),
        banner,
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tr;
    final feedAsync = ref.watch(marketFeedProvider);
    final feed = feedAsync.value;

    return LayoutBuilder(
      builder: (context, constraints) {
        final wide = constraints.maxWidth >= _wideBreakpoint;
        final padding = _listPadding(wide: wide);

        if (feed == null) {
          if (feedAsync.hasError) {
            return _withHarvestBanner(
              context,
              RefreshIndicator(
                onRefresh: () =>
                    ref.read(marketFeedProvider.notifier).refresh(),
                child: ListView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: padding,
                  children: [
                    _RetryCard(
                      message:
                          context.accessIssue(feedAsync.error) ??
                          t(
                            'Couldn’t load listings. Retry',
                            'မရရှိပါ။ ထပ်ကြိုးစားပါ',
                          ),
                      onRetry: () => ref.invalidate(marketFeedProvider),
                    ),
                  ],
                ),
              ),
              wide: wide,
            );
          }
          return _withHarvestBanner(
            context,
            RefreshIndicator(
              onRefresh: () => ref.read(marketFeedProvider.notifier).refresh(),
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: padding,
                children: const [
                  SizedBox(height: 32),
                  Center(child: CircularProgressIndicator()),
                ],
              ),
            ),
            wide: wide,
          );
        }

        final rows = feed.rows;
        final trailingCount = rows.isEmpty ? 0 : 1;
        final content = RefreshIndicator(
          onRefresh: () => ref.read(marketFeedProvider.notifier).refresh(),
          child: ListView.builder(
            controller: _scroll,
            physics: const AlwaysScrollableScrollPhysics(),
            scrollCacheExtent: const ScrollCacheExtent.pixels(600),
            addAutomaticKeepAlives: false,
            padding: padding,
            itemCount: 1 + rows.length + trailingCount,
            itemBuilder: (context, index) {
              if (index == 0) {
                if (rows.isEmpty) {
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 2),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (feed.error != null) ...[
                          _InlineError(
                            message:
                                context.accessIssue(feed.error) ??
                                t(
                                  'Couldn’t refresh listings. Pull down to retry.',
                                  'မရရှိပါ။ အောက်သို့ဆွဲ၍ ထပ်ကြိုးစားပါ။',
                                ),
                          ),
                          const SizedBox(height: 10),
                        ],
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                t('Latest produce', 'အသစ်တင်ထားသော သီးနှံများ'),
                                style: Theme.of(context).textTheme.titleLarge,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 22),
                        FarmCard(
                          padding: EdgeInsets.zero,
                          child: FarmEmptyState(
                            icon: Icons.agriculture_outlined,
                            title: t(
                              'No produce for sale yet. Add the first listing above.',
                              'ရောင်းရန် သီးနှံမရှိသေးပါ။ အပေါ်မှ စတင်တင်နိုင်ပါသည်။',
                            ),
                          ),
                        ),
                      ],
                    ),
                  );
                }
                return Padding(
                  padding: const EdgeInsets.fromLTRB(0, 0, 0, 14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (feed.error != null) ...[
                        _InlineError(
                          message:
                              context.accessIssue(feed.error) ??
                              t(
                                'Couldn’t refresh listings. Pull down to retry.',
                                'မရရှိပါ။ အောက်သို့ဆွဲ၍ ထပ်ကြိုးစားပါ။',
                              ),
                        ),
                        const SizedBox(height: 10),
                      ],
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              t('Latest produce', 'အသစ်တင်ထားသော သီးနှံများ'),
                              style: Theme.of(context).textTheme.titleLarge,
                            ),
                          ),
                          FarmPill(
                            label: t(
                              '${rows.length} shown',
                              '${rows.length} ခု',
                            ),
                            foreground: context.appColors.brandStrong,
                            background: context.appColors.brandTint,
                          ),
                        ],
                      ),
                    ],
                  ),
                );
              }
              if (index > rows.length) {
                return _buildFooter(context, feed);
              }
              final row = rows[index - 1];
              return Padding(
                padding: const EdgeInsets.only(bottom: 14),
                child: MarketListingCard(
                  row: row,
                  onChanged: () =>
                      ref.read(marketFeedProvider.notifier).refresh(),
                ),
              );
            },
          ),
        );

        return _withHarvestBanner(context, content, wide: wide);
      },
    );
  }

  Widget _buildFooter(BuildContext context, MarketFeedState feed) {
    final t = context.tr;
    final colors = context.appColors;
    if (feed.loadingMore) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 18),
        child: Center(
          child: SizedBox(
            width: 24,
            height: 24,
            child: CircularProgressIndicator(strokeWidth: 2.4),
          ),
        ),
      );
    }
    if (feed.error != null) {
      return Padding(
        padding: const EdgeInsets.only(top: 4, bottom: 12),
        child: Center(
          child: FarmActionButton(
            label: t('Load more', 'နောက်ထပ်ကြည့်ရန်'),
            icon: Icons.refresh,
            variant: FarmButtonVariant.outline,
            expand: false,
            height: 48,
            padding: const EdgeInsets.symmetric(horizontal: 18),
            labelStyle: const TextStyle(fontSize: 14),
            onPressed: () => ref.read(marketFeedProvider.notifier).loadMore(),
          ),
        ),
      );
    }
    if (feed.hasMore) {
      return Padding(
        padding: const EdgeInsets.only(top: 2, bottom: 12),
        child: Center(
          child: FarmActionButton(
            label: t('Load more produce', 'နောက်ထပ် သီးနှံများ ကြည့်ရန်'),
            variant: FarmButtonVariant.text,
            expand: false,
            height: 48,
            labelStyle: const TextStyle(fontSize: 14),
            onPressed: () => ref.read(marketFeedProvider.notifier).loadMore(),
          ),
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Row(
        children: [
          Expanded(child: Divider(color: colors.borderSubtle)),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10),
            child: Text(
              t('You’re all caught up', 'အားလုံး ကြည့်ပြီးပါပြီ'),
              style: Theme.of(context).textTheme.bodySmall
                  ?.copyWith(color: colors.textMuted),
            ),
          ),
          Expanded(child: Divider(color: colors.borderSubtle)),
        ],
      ),
    );
  }
}

class _RetryCard extends StatelessWidget {
  const _RetryCard({required this.message, required this.onRetry});
  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return FarmCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(message, style: Theme.of(context).textTheme.bodyMedium),
          const SizedBox(height: 10),
          FarmActionButton(
            label: context.tr('Retry', 'ထပ်စမ်းပါ'),
            icon: Icons.refresh,
            variant: FarmButtonVariant.outline,
            height: 48,
            onPressed: onRetry,
          ),
        ],
      ),
    );
  }
}

class _InlineError extends StatelessWidget {
  const _InlineError({required this.message});
  final String message;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    return FarmTipBanner(
      icon: Icons.info_outline,
      text: message,
      color: colors.accentHarvest,
      background: colors.accentHarvestTint.withValues(alpha: 0.7),
      borderColor: colors.accentHarvest.withValues(alpha: 0.25),
    );
  }
}

// ─── Listing card ────────────────────────────────────────

class MarketListingCard extends ConsumerWidget {
  const MarketListingCard({
    super.key,
    required this.row,
    required this.onChanged,
    this.mapBuilder,
  });

  final models.Row row;
  final VoidCallback onChanged;

  /// Optional override for the map route (tests inject an offline tile
  /// provider). Defaults to the in-app [MarketMapScreen].
  final Widget Function(
    BuildContext context,
    double latitude,
    double longitude,
    String? title,
  )?
  mapBuilder;

  Future<void> _openMap(
    BuildContext context,
    models.Row row,
    LatLng point,
  ) async {
    final title = row.data['product']?.toString();
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (routeContext) =>
            mapBuilder?.call(
              routeContext,
              point.latitude,
              point.longitude,
              title,
            ) ??
            MarketMapScreen(
              latitude: point.latitude,
              longitude: point.longitude,
              title: title,
            ),
      ),
    );
  }

  Future<void> _edit(BuildContext context, WidgetRef ref) async {
    final saved = await Navigator.of(
      context,
    ).push<bool>(MaterialPageRoute(builder: (_) => SellScreen(existing: row)));
    if (!context.mounted || saved != true) return;
    onChanged();
    context.message('Listing updated', 'ပြင်ဆင်ပြီးပါပြီ');
  }

  Future<void> _remove(BuildContext context, WidgetRef ref) async {
    final t = context.tr;
    final remove = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(
          t('Remove listing and photo?', 'သီးနှံနှင့် ဓာတ်ပုံကို ဖျက်မလား။'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c),
            child: Text(t('Cancel', 'မလုပ်တော့ပါ')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(c, true),
            child: Text(t('Remove', 'ဖျက်မည်')),
          ),
        ],
      ),
    );
    if (remove != true || !context.mounted) return;
    final repo = ref.read(marketProvider);
    try {
      await repo.remove(row);
    } on PhotoCleanupFailed {
      if (context.mounted) {
        context.message(
          'Listing removed, but the photo could not be removed.',
          'ကြော်ငြာကို ဖျက်ပြီးပါပြီ။ ဓာတ်ပုံကို ဖျက်၍မရပါ။',
        );
      }
    } catch (_) {
      if (context.mounted) {
        context.message('Couldn’t finish removal', 'ဖျက်၍မရပါ');
      }
    }
    onChanged();
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = context.tr;
    final colors = context.appColors;
    final data = row.data;
    final repo = ref.watch(marketProvider);
    final isOwnPost = repo.owns(row);
    final dry = data['condition'] == 'dry';
    final pending = data['_pending'] == true;
    final unit = data['price_unit'] == 'tin' ? Unit.tin : Unit.viss;
    final seller = data['seller_name'];
    final place = context.marketLocation(data);
    final coordinates = listingCoordinates(data);

    return FarmCard(
      padding: EdgeInsets.zero,
      blur: 0,
      glow: false,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (isOwnPost)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              color: colors.leafMist50,
              child: Row(
                children: [
                  FarmIconBadge(
                    icon: Icons.verified_user_outlined,
                    size: 26,
                    iconSize: 14,
                    radius: 8,
                    background: colors.brandTint,
                    foreground: colors.brandStrong,
                  ),
                  const SizedBox(width: 8),
                  Text(
                    t('Your post', 'သင်တင်ထားသော ပို့စ်'),
                    style: Theme.of(context).textTheme.labelMedium?.copyWith(
                      color: colors.brandStrong,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
          AspectRatio(
            aspectRatio: 16 / 10,
            child: LayoutBuilder(
              builder: (context, constraints) {
                final cacheWidth =
                    constraints.hasBoundedWidth && constraints.maxWidth > 0
                    ? (constraints.maxWidth *
                              MediaQuery.devicePixelRatioOf(context))
                          .round()
                    : null;
                return Consumer(
                  builder: (context, ref, _) => ref
                      .watch(_photoProvider(listingPhoto(row)))
                      .when(
                        data: (bytes) => Image.memory(
                          bytes,
                          fit: BoxFit.cover,
                          cacheWidth: cacheWidth,
                          errorBuilder: (_, _, _) =>
                              _PhotoFallback(icon: Icons.broken_image_outlined),
                        ),
                        error: (_, _) =>
                            _PhotoFallback(icon: Icons.broken_image_outlined),
                        loading: () => const _PhotoFallback(loading: true),
                      ),
                );
              },
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Text(
                        data['product'],
                        style: Theme.of(context).textTheme.titleLarge,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        FarmPill(
                          label: dry ? t('Dry', 'အခြောက်') : t('Wet', 'အစို'),
                          icon: dry
                              ? Icons.wb_sunny_outlined
                              : Icons.water_drop_outlined,
                          foreground: dry
                              ? colors.accentHarvest
                              : colors.accentInfo,
                          background: dry
                              ? colors.accentHarvestTint
                              : colors.accentInfoTint,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 6,
                          ),
                        ),
                        if (pending) ...[
                          const SizedBox(height: 4),
                          FarmPill(
                            label: t('Pending sync', 'အော့ဖ်လိုင်း'),
                            icon: Icons.cloud_upload_outlined,
                            foreground: colors.accentInfo,
                            background: colors.accentInfoTint,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 5,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  '${data["price_mmk"]} ကျပ် / ${unit.label}',
                  style: TextStyle(
                    fontWeight: FontWeight.w600,
                    fontSize: 18,
                    color: colors.accentHarvest,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  weights(data['quantity_viss']),
                  style: Theme.of(context).textTheme.bodySmall
                      ?.copyWith(color: colors.textMuted),
                ),
                const SizedBox(height: 8),
                if (seller is String && seller.trim().isNotEmpty)
                  _Detail(icon: Icons.person_outline, text: seller),
                if (place != null)
                  _Detail(icon: Icons.location_on_outlined, text: place),
                if (coordinates != null) ...[
                  const SizedBox(height: 8),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: OutlinedButton.icon(
                      key: ValueKey('listing_map_${row.$id}'),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: colors.brandStrong,
                        side: BorderSide(
                          color: colors.brandStrong.withValues(alpha: 0.35),
                        ),
                        minimumSize: const Size(0, 40),
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      onPressed: () => _openMap(context, row, coordinates),
                      icon: const Icon(Icons.map_outlined, size: 18),
                      label: Text(t('View on map', 'မြေပုံပေါ်ကြည့်ရန်')),
                    ),
                  ),
                ],
                const Divider(height: 24),
                Row(
                  children: [
                    Expanded(
                      child: TextButton.icon(
                        style: TextButton.styleFrom(
                          foregroundColor: colors.brandStrong,
                          minimumSize: const Size(0, 44),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        icon: const Icon(Icons.copy, size: 18),
                        label: Text(
                          data['contact'],
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        onPressed: () async {
                          await Clipboard.setData(
                            ClipboardData(text: data['contact']),
                          );
                          if (context.mounted) {
                            context.message(
                              'Phone number copied',
                              'ဖုန်းနံပါတ် ကူးယူပြီးပါပြီ',
                            );
                          }
                        },
                      ),
                    ),
                    if (isOwnPost) ...[
                      IconButton(
                        tooltip: t('Edit listing', 'ပြင်ဆင်ရန်'),
                        icon: const Icon(Icons.edit_outlined),
                        onPressed: () => _edit(context, ref),
                      ),
                      IconButton(
                        tooltip: t('Remove listing', 'ဖယ်ရှားရန်'),
                        icon: const Icon(Icons.delete_outline),
                        onPressed: () => _remove(context, ref),
                      ),
                    ],
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _PhotoFallback extends StatelessWidget {
  const _PhotoFallback({this.icon, this.loading = false});
  final IconData? icon;
  final bool loading;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    return ColoredBox(
      color: colors.leafMist50,
      child: Center(
        child: loading
            ? const SizedBox(
                width: 24,
                height: 24,
                child: CircularProgressIndicator(strokeWidth: 2.4),
              )
            : Icon(
                icon ?? Icons.image_outlined,
                size: 38,
                color: colors.brandStrong,
              ),
      ),
    );
  }
}

class _Detail extends StatelessWidget {
  const _Detail({required this.icon, required this.text});
  final IconData icon;
  final String text;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 6),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 1),
          child: Icon(icon, size: 18, color: context.appColors.brandStrong),
        ),
        const SizedBox(width: 8),
        Expanded(child: Text(text)),
      ],
    ),
  );
}

// ─── Sell / edit screen ──────────────────────────────────

class SellScreen extends ConsumerStatefulWidget {
  const SellScreen({super.key, this.existing});
  final models.Row? existing;
  @override
  ConsumerState<SellScreen> createState() => _SellScreenState();
}

class _SellScreenState extends ConsumerState<SellScreen> {
  final name = TextEditingController(),
      amount = TextEditingController(),
      rate = TextEditingController(),
      seller = TextEditingController(),
      phone = TextEditingController();
  Unit priceUnit = Unit.viss, stockUnit = Unit.viss;
  String? condition;
  Uint8List? bytes;
  String extension = '';
  bool busy = false;
  String? error;
  bool useLatestLocation = false;
  bool get editing => widget.existing != null;

  @override
  void initState() {
    super.initState();
    final data = widget.existing?.data;
    if (data == null) return;
    name.text = data['product'];
    seller.text = data['seller_name'] ?? '';
    phone.text = data['contact'];
    condition = data['condition'];
    rate.text = data['price_mmk'].toString();
    priceUnit = data['price_unit'] == 'tin' ? Unit.tin : Unit.viss;
    stockUnit = data['stock_unit'] == 'tin' ? Unit.tin : Unit.viss;
    amount.text = number(data['quantity_viss'] / stockUnit.weight);
  }

  Map<String, dynamic> selectedLocation(FarmLocationState state) {
    final data = widget.existing?.data;
    if (data != null &&
        !useLatestLocation &&
        context.marketLocation(data) != null) {
      return {
        for (final key in ['latitude', 'longitude', 'town_id']) key: data[key],
      };
    }
    return listingLocation(state);
  }

  @override
  void dispose() {
    for (final field in [name, amount, rate, seller, phone]) {
      field.dispose();
    }
    super.dispose();
  }

  Future<void> pick(ImageSource source) async {
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final file = await ImagePicker().pickImage(
        source: source,
        maxWidth: 1600,
        maxHeight: 1600,
        imageQuality: 82,
      );
      if (file == null) return;
      final ext = file.name.split('.').last.toLowerCase();
      if (!['jpg', 'jpeg', 'png', 'webp'].contains(ext) ||
          await file.length() > 5242880) {
        throw const FormatException();
      }
      final image = await file.readAsBytes();
      if (mounted) {
        setState(() {
          bytes = image;
          extension = ext;
        });
      }
    } catch (_) {
      if (mounted) {
        context.message(
          'Choose a JPG, PNG or WebP up to 5 MB. Check photo access.',
          'ဓာတ်ပုံခွင့်ပြုချက် စစ်ဆေးပါ။ 5 MB အောက် JPG၊ PNG သို့မဟုတ် WebP ရွေးပါ။',
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> publish() async {
    final t = context.tr;
    final quantity = stock(amount.text, stockUnit), mmk = price(rate.text);
    final location = selectedLocation(ref.read(farmLocationControllerProvider));
    final contact = digits(phone.text).replaceAll(RegExp(r'[\s-]'), '');
    String? issue;
    if (bytes == null && !editing) {
      issue = t('Add a product photo', 'သီးနှံဓာတ်ပုံ ထည့်ပါ');
    } else if (name.text.trim().isEmpty) {
      issue = t('Enter a product name', 'သီးနှံအမည် ထည့်ပါ');
    } else if (condition == null) {
      issue = t('Choose dry or wet', 'အစို သို့မဟုတ် အခြောက် ရွေးပါ');
    } else if (mmk == null) {
      issue = t(
        'Enter a whole price from 1 to 1,000,000,000 MMK',
        'ဈေးနှုန်း ၁ မှ ၁၀၀၀၀၀၀၀၀ ကျပ်အတွင်း ထည့်ပါ',
      );
    } else if (quantity == null) {
      issue = t(
        'Enter positive stock up to 15 million viss, maximum 3 decimals',
        'ပိဿာ ၁၅ သန်းအထိ ဒဿမ ၃ နေရာအတွင်း ထည့်ပါ',
      );
    } else if (seller.text.trim().isEmpty) {
      issue = t('Enter your name', 'ရောင်းသူအမည် ထည့်ပါ');
    } else if (context.marketLocation(location) == null) {
      issue = t(
        'Save your farm location on the home screen first.',
        'ပင်မစာမျက်နှာတွင် တည်နေရာကို အရင်သိမ်းပါ။',
      );
    } else if (!RegExp(r'^\+?[0-9]{7,15}$').hasMatch(contact)) {
      issue = t('Enter a valid phone number', 'ဖုန်းနံပါတ် မှန်ကန်စွာ ထည့်ပါ');
    }
    setState(() => error = issue);
    if (issue != null) return;
    setState(() => busy = true);
    try {
      await ref.read(marketProvider).save(bytes, extension, {
        'product': name.text.trim(),
        'condition': condition,
        'seller_name': seller.text.trim(),
        'latitude': location['latitude'],
        'longitude': location['longitude'],
        'town_id': location['town_id'],
        'stock_unit': stockUnit.name,
        'contact': contact,
        'price_unit': priceUnit.name,
        'quantity_viss': quantity,
        'price_mmk': mmk,
      }, existing: widget.existing);
      if (mounted) Navigator.pop(context, true);
    } on PhotoCleanupFailed {
      if (mounted) {
        context.message(
          'Saved, but the old photo could not be removed.',
          'သိမ်းပြီးပါပြီ။ ဓာတ်ပုံဟောင်းကို ဖျက်၍မရပါ။',
        );
        Navigator.pop(context, true);
      }
    } catch (failure) {
      if (mounted) {
        setState(() {
          busy = false;
          error =
              context.accessIssue(failure) ??
              t(
                'Couldn’t publish. Check your connection and try again.',
                'တင်၍မရပါ။ အင်တာနက် စစ်ဆေးပြီး ထပ်ကြိုးစားပါ။',
              );
        });
      }
    }
  }

  Widget units(Unit value, ValueChanged<Unit> change) => SegmentedButton<Unit>(
    segments: [
      for (final u in Unit.values)
        ButtonSegment(value: u, label: Text(u.label)),
    ],
    selected: {value},
    showSelectedIcon: false,
    onSelectionChanged: (s) => setState(() => change(s.first)),
  );

  Widget _photoPreview(
    BuildContext context,
    String Function(String, String) t,
    AppColors colors,
  ) {
    if (bytes != null) {
      return Image.memory(
        bytes!,
        fit: BoxFit.cover,
        errorBuilder: (_, _, _) =>
            const _PhotoFallback(icon: Icons.broken_image_outlined),
      );
    }
    final existing = widget.existing;
    if (existing != null) {
      return Consumer(
        builder: (context, ref, _) => ref
            .watch(_photoProvider(listingPhoto(existing)))
            .when(
              data: (image) => Image.memory(
                image,
                fit: BoxFit.cover,
                cacheWidth: 900,
                errorBuilder: (_, _, _) =>
                    const _PhotoFallback(icon: Icons.broken_image_outlined),
              ),
              error: (_, _) =>
                  const _PhotoFallback(icon: Icons.broken_image_outlined),
              loading: () => const _PhotoFallback(loading: true),
            ),
      );
    }
    return Container(
      color: colors.leafMist50,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          FarmIconBadge(
            icon: Icons.add_photo_alternate_outlined,
            size: 58,
            iconSize: 28,
            radius: 16,
            background: colors.bgSurface,
            foreground: colors.brandStrong,
          ),
          const SizedBox(height: 8),
          Text(
            t('Add a clear crop photo', 'သီးနှံဓာတ်ပုံ ရှင်းလင်းစွာ ထည့်ပါ'),
            style: Theme.of(context).textTheme.bodySmall
                ?.copyWith(color: colors.brandStrong),
          ),
        ],
      ),
    );
  }

  Widget _sectionTitle(BuildContext context, String text, IconData icon) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: FarmSectionHeader(icon: icon, title: text),
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tr;
    final colors = context.appColors;
    final quantity = stock(amount.text, stockUnit), mmk = price(rate.text);
    final place = context.marketLocation(
      selectedLocation(ref.watch(farmLocationControllerProvider)),
    );
    return PopScope(
      canPop: !busy,
      child: Scaffold(
        appBar: AppBar(
          leading: Navigator.of(context).canPop()
              ? const FarmBackButton()
              : null,
          title: Text(
            editing
                ? t('Edit listing', 'ကြော်ငြာ ပြင်ဆင်ရန်')
                : t('Sell your harvest', 'သီးနှံရောင်းမည်'),
          ),
        ),
        body: FarmAmbientBackground(
          child: SafeArea(
            child: AbsorbPointer(
              absorbing: busy,
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 580),
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        FarmGlassSurface(
                          padding: EdgeInsets.zero,
                          radius: FarmLayout.radiusCard,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              AspectRatio(
                                aspectRatio: 3.0,
                                child: _photoPreview(context, t, colors),
                              ),
                              Padding(
                                padding: const EdgeInsets.fromLTRB(
                                  12,
                                  8,
                                  12,
                                  12,
                                ),
                                child: Row(
                                  children: [
                                    Expanded(
                                      child: FarmActionButton(
                                        label: t('Camera', 'ကင်မရာ'),
                                        icon: Icons.photo_camera_outlined,
                                        variant: FarmButtonVariant.outline,
                                        height: 48,
                                        labelStyle: const TextStyle(
                                          fontSize: 14,
                                        ),
                                        onPressed: () =>
                                            pick(ImageSource.camera),
                                      ),
                                    ),
                                    const SizedBox(width: 10),
                                    Expanded(
                                      child: FarmActionButton(
                                        label: t('Gallery', 'ဓာတ်ပုံများ'),
                                        icon: Icons.photo_library_outlined,
                                        variant: FarmButtonVariant.outline,
                                        height: 48,
                                        labelStyle: const TextStyle(
                                          fontSize: 14,
                                        ),
                                        onPressed: () =>
                                            pick(ImageSource.gallery),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 10),
                        FarmCard(
                          padding: EdgeInsets.zero,
                          child: Padding(
                            padding: const EdgeInsets.all(16),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                _sectionTitle(
                                  context,
                                  t('Crop details', 'သီးနှံအချက်အလက်'),
                                  Icons.grass_outlined,
                                ),
                                TextField(
                                  controller: name,
                                  maxLength: 80,
                                  decoration: InputDecoration(
                                    labelText: t('Product name', 'သီးနှံအမည်'),
                                    prefixIcon: const Icon(
                                      Icons.inventory_2_outlined,
                                    ),
                                    counterText: '',
                                  ),
                                ),
                                const SizedBox(height: 8),
                                SegmentedButton<String>(
                                  segments: [
                                    ButtonSegment(
                                      value: 'dry',
                                      icon: const Icon(Icons.sunny, size: 18),
                                      label: Text(t('Dry', 'အခြောက်')),
                                    ),
                                    ButtonSegment(
                                      value: 'wet',
                                      icon: const Icon(
                                        Icons.water_drop,
                                        size: 18,
                                      ),
                                      label: Text(t('Wet', 'အစို')),
                                    ),
                                  ],
                                  selected: {?condition},
                                  emptySelectionAllowed: true,
                                  onSelectionChanged: (s) =>
                                      setState(() => condition = s.firstOrNull),
                                ),
                                const SizedBox(height: 16),
                                _sectionTitle(
                                  context,
                                  t(
                                    'Price and stock',
                                    'ဈေးနှုန်းနှင့် လက်ကျန်',
                                  ),
                                  Icons.sell_outlined,
                                ),
                                TextField(
                                  controller: rate,
                                  keyboardType: TextInputType.number,
                                  onChanged: (_) => setState(() {}),
                                  decoration: InputDecoration(
                                    labelText: t(
                                      'Price (MMK)',
                                      'ဈေးနှုန်း (ကျပ်)',
                                    ),
                                    suffixText: '/ ၁ ${priceUnit.label}',
                                  ),
                                ),
                                const SizedBox(height: 6),
                                Align(
                                  alignment: Alignment.centerLeft,
                                  child: units(priceUnit, (u) => priceUnit = u),
                                ),
                                const SizedBox(height: 10),
                                TextField(
                                  controller: amount,
                                  keyboardType:
                                      const TextInputType.numberWithOptions(
                                        decimal: true,
                                      ),
                                  onChanged: (_) => setState(() {}),
                                  decoration: InputDecoration(
                                    labelText: t(
                                      'Available quantity',
                                      'ရောင်းမည့် ပမာဏ',
                                    ),
                                    suffixText: stockUnit.label,
                                  ),
                                ),
                                const SizedBox(height: 6),
                                Align(
                                  alignment: Alignment.centerLeft,
                                  child: units(stockUnit, (u) => stockUnit = u),
                                ),
                                const SizedBox(height: 10),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 12,
                                    vertical: 10,
                                  ),
                                  decoration: BoxDecoration(
                                    color: colors.accentHarvestTint.withValues(
                                      alpha: 0.65,
                                    ),
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  child: Column(
                                    children: [
                                      Text(
                                        quantity == null
                                            ? '၁ တင်း = ၁၅ ပိဿာ'
                                            : weights(quantity),
                                        textAlign: TextAlign.center,
                                        style: Theme.of(context)
                                            .textTheme
                                            .bodySmall
                                            ?.copyWith(color: colors.textMain),
                                      ),
                                      if (quantity != null && mmk != null) ...[
                                        const SizedBox(height: 2),
                                        Text(
                                          '${t("Estimated total", "ခန့်မှန်း စုစုပေါင်း")}  ${(quantity * mmk / priceUnit.weight).round()} ကျပ်',
                                          style: Theme.of(context)
                                              .textTheme
                                              .titleSmall
                                              ?.copyWith(
                                                color: colors.accentHarvest,
                                                fontWeight: FontWeight.w600,
                                              ),
                                        ),
                                      ],
                                    ],
                                  ),
                                ),
                                const SizedBox(height: 16),
                                _sectionTitle(
                                  context,
                                  t(
                                    'Seller and pickup',
                                    'ရောင်းသူနှင့် လာယူရမည့်နေရာ',
                                  ),
                                  Icons.person_outline,
                                ),
                                TextField(
                                  controller: seller,
                                  maxLength: 80,
                                  textCapitalization: TextCapitalization.words,
                                  autofillHints: const [AutofillHints.name],
                                  textInputAction: TextInputAction.next,
                                  decoration: InputDecoration(
                                    prefixIcon: const Icon(
                                      Icons.person_outline,
                                    ),
                                    labelText: t(
                                      'Seller name *',
                                      'ရောင်းသူအမည် *',
                                    ),
                                    counterText: '',
                                  ),
                                ),
                                const SizedBox(height: 10),
                                TextField(
                                  controller: phone,
                                  keyboardType: TextInputType.phone,
                                  decoration: InputDecoration(
                                    prefixIcon: const Icon(
                                      Icons.phone_outlined,
                                    ),
                                    labelText: t(
                                      'Seller phone',
                                      'ရောင်းသူ ဖုန်းနံပါတ်',
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 10),
                                Material(
                                  color: colors.leafMist50,
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(12),
                                    side: BorderSide(
                                      color: colors.borderSubtle,
                                    ),
                                  ),
                                  clipBehavior: Clip.antiAlias,
                                  child: Padding(
                                    padding: const EdgeInsets.all(10),
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Row(
                                          children: [
                                            Icon(
                                              Icons.location_on_outlined,
                                              size: 17,
                                              color: colors.brandStrong,
                                            ),
                                            const SizedBox(width: 6),
                                            Expanded(
                                              child: Text(
                                                place ??
                                                    t(
                                                      'No location saved',
                                                      'တည်နေရာ မသိမ်းရသေးပါ',
                                                    ),
                                                style: Theme.of(context)
                                                    .textTheme
                                                    .bodyMedium
                                                    ?.copyWith(
                                                      color: colors.textMain,
                                                    ),
                                              ),
                                            ),
                                          ],
                                        ),
                                        if (editing &&
                                            context.marketLocation(
                                                  widget.existing!.data,
                                                ) !=
                                                null)
                                          SwitchListTile(
                                            contentPadding: EdgeInsets.zero,
                                            dense: true,
                                            title: Text(
                                              t(
                                                'Use latest saved location',
                                                'နောက်ဆုံး သိမ်းထားသော တည်နေရာသုံးမည်',
                                              ),
                                            ),
                                            value: useLatestLocation,
                                            onChanged: (v) => setState(
                                              () => useLatestLocation = v,
                                            ),
                                          ),
                                      ],
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 10),
                                Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Icon(
                                      Icons.info_outline,
                                      size: 16,
                                      color: colors.textMuted,
                                    ),
                                    const SizedBox(width: 6),
                                    Expanded(
                                      child: Text(
                                        t(
                                          'Everyone in the market can see your name, phone number, photo and the location shown above.',
                                          'ဈေးကွက်အသုံးပြုသူအားလုံး သင့်အမည်၊ ဖုန်းနံပါတ်၊ ဓာတ်ပုံနှင့် အထက်ပါ တည်နေရာကို မြင်နိုင်ပါသည်။',
                                        ),
                                        style: Theme.of(context)
                                            .textTheme
                                            .bodySmall
                                            ?.copyWith(color: colors.textMuted),
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ),
                        if (error != null) ...[
                          const SizedBox(height: 10),
                          Container(
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: Theme.of(context)
                                  .colorScheme
                                  .errorContainer
                                  .withValues(alpha: 0.6),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Text(
                              error!,
                              style: TextStyle(
                                color: Theme.of(context)
                                    .colorScheme
                                    .onErrorContainer,
                              ),
                            ),
                          ),
                        ],
                        const SizedBox(height: 10),
                        if (busy)
                          const LinearProgressIndicator()
                        else
                          FarmActionButton(
                            label: editing
                                ? t('Save changes', 'ပြင်ဆင်ချက် သိမ်းမည်')
                                : t('Publish listing', 'ရောင်းရန် တင်မည်'),
                            icon: editing ? Icons.save_outlined : Icons.publish,
                            height: 54,
                            onPressed: publish,
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

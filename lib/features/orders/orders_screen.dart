import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/i18n/l10n_ext.dart';
import '../../core/services/auth/session_provider.dart';
import '../../core/services/disease/disease_data_service.dart';
import '../../core/services/shops/shop_catalog.dart';
import '../../core/services/shops/shop_order_repository.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/appwrite_file_image.dart';
import '../../core/widgets/farm_ui_kit.dart';
import '../../core/widgets/product_buy_sheet.dart';

class OrdersScreen extends ConsumerWidget {
  const OrdersScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final userId = ref.watch(currentUserIdProvider);
    return Scaffold(
      appBar: AppBar(
        leading: Navigator.of(context).canPop() ? const FarmBackButton() : null,
        title: Text(context.tr('My orders', 'ကျွန်ုပ်၏ အော်ဒါများ')),
      ),
      body: FarmAmbientBackground(
        child: _OrdersBody(key: ValueKey(userId), userId: userId),
      ),
    );
  }
}

class _OrdersBody extends ConsumerStatefulWidget {
  const _OrdersBody({super.key, required this.userId});
  final String userId;

  @override
  ConsumerState<_OrdersBody> createState() => _OrdersBodyState();
}

enum _OrderFilter { all, pending, completed, cancelled }

bool _matchesOrderFilter(OrderRow order, _OrderFilter filter) {
  final status = order.status.trim().toLowerCase();
  switch (filter) {
    case _OrderFilter.all:
      return true;
    case _OrderFilter.pending:
      return order.canCancel;
    case _OrderFilter.completed:
      return status == 'confirmed' ||
          status == 'completed' ||
          status == 'delivered' ||
          status == 'fulfilled';
    case _OrderFilter.cancelled:
      return order.isCancelledStatus;
  }
}

class _OrdersBodyState extends ConsumerState<_OrdersBody> {
  static const int _pageSize = 20;
  final ScrollController _scrollController = ScrollController();

  final List<OrderRow> _orders = [];
  final Set<String> _cancellingIds = {};
  Map<String, Shop> _shopById = const {};
  Map<String, Product> _productById = const {};
  String? _nextCursor;
  bool _hasMore = false;
  bool _loadingInitial = true;
  bool _loadingMore = false;
  bool _catalogLoaded = false;
  Object? _initialError;
  Object? _loadMoreError;
  int _generation = 0;
  _OrderFilter _filter = _OrderFilter.all;

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_onScroll);
    _loadInitial();
  }

  @override
  void dispose() {
    _scrollController.removeListener(_onScroll);
    _scrollController.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (!_scrollController.hasClients) return;
    if (_scrollController.position.extentAfter < 400) {
      _loadMore();
    }
  }

  List<OrderRow> _dedupe(List<OrderRow> rows) {
    final seen = <String>{};
    return [
      for (final row in rows)
        if (seen.add(row.id)) row,
    ];
  }

  void _scheduleFillCheck() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_hasMore || _loadingMore || _loadMoreError != null) {
        return;
      }
      if (!_scrollController.hasClients) return;
      if (_scrollController.position.extentAfter < 400) {
        _loadMore();
      }
    });
  }

  void _selectFilter(_OrderFilter filter) {
    if (_filter == filter) return;
    setState(() => _filter = filter);
    if (_scrollController.hasClients) {
      _scrollController.jumpTo(0);
    }
    _scheduleFillCheck();
  }

  Future<void> _loadInitial({bool refresh = false}) async {
    final gen = ++_generation;
    if (mounted) {
      setState(() {
        if (!refresh) {
          _loadingInitial = true;
          _orders.clear();
          _nextCursor = null;
          _hasMore = false;
        }
        _initialError = null;
        _loadMoreError = null;
        _loadingMore = false;
      });
    }

    final repo = ref.read(shopOrderRepositoryProvider);
    final data = ref.read(diseaseDataServiceProvider);
    final pageFuture = repo.listForUserPage(widget.userId, limit: _pageSize);
    final shopsFuture = _catalogLoaded ? null : data.fetchAllShops();
    final productsFuture = _catalogLoaded ? null : data.fetchAllProducts();
    try {
      final page = await pageFuture;
      final shops = shopsFuture == null ? null : await shopsFuture;
      final products = productsFuture == null ? null : await productsFuture;
      if (!mounted || gen != _generation) return;
      setState(() {
        if (shops != null) _shopById = {for (final s in shops) s.id: s};
        if (products != null) {
          _productById = {for (final p in products) p.id: p};
        }
        _catalogLoaded = true;
        _orders
          ..clear()
          ..addAll(_dedupe(page.rows));
        _nextCursor = page.nextCursor;
        _hasMore = page.hasMore;
        _loadingInitial = false;
        _initialError = null;
        _loadMoreError = null;
      });
      _scheduleFillCheck();
    } catch (error) {
      if (!mounted || gen != _generation) return;
      if (refresh && _orders.isNotEmpty) {
        setState(() => _loadingInitial = false);
        ScaffoldMessenger.maybeOf(context)?.showSnackBar(
          SnackBar(
            content: Text(
              context.tr(
                'Could not load your orders. Check your connection and try again.',
                'သင့်အော်ဒါများကို မရယူနိုင်ပါ။ အင်တာနက် စစ်ဆေးပြီး ထပ်ကြိုးစားပါ။',
              ),
            ),
          ),
        );
        return;
      }
      setState(() {
        _loadingInitial = false;
        _loadingMore = false;
        _initialError = error;
      });
    }
  }

  Future<void> _loadMore({bool retry = false}) async {
    if (_loadingInitial || _loadingMore || !_hasMore) return;
    if (_loadMoreError != null && !retry) return;
    final gen = _generation;
    setState(() {
      _loadingMore = true;
      _loadMoreError = null;
    });
    try {
      final page = await ref
          .read(shopOrderRepositoryProvider)
          .listForUserPage(
            widget.userId,
            limit: _pageSize,
            cursor: _nextCursor,
          );
      if (!mounted || gen != _generation) return;
      setState(() {
        final seen = {for (final order in _orders) order.id};
        _orders.addAll(page.rows.where((row) => seen.add(row.id)));
        _nextCursor = page.nextCursor;
        _hasMore = page.hasMore;
        _loadingMore = false;
        _loadMoreError = null;
      });
      _scheduleFillCheck();
    } catch (error) {
      if (!mounted || gen != _generation) return;
      setState(() {
        _loadingMore = false;
        _loadMoreError = error;
      });
    }
  }

  void _goBrowse() {
    if (context.canPop()) {
      context.pop();
    } else {
      context.go('/');
    }
  }

  Future<void> _confirmCancel(OrderRow order) async {
    if (_cancellingIds.contains(order.id)) return;
    setState(() => _cancellingIds.add(order.id));
    OrderRow? updated;
    try {
      updated = await showDialog<OrderRow>(
        context: context,
        builder: (_) => _CancelOrderDialog(
          order: order,
          onConfirm: () => ref
              .read(shopOrderRepositoryProvider)
              .cancelOrder(userId: widget.userId, rowId: order.id),
        ),
      );
    } finally {
      if (mounted) {
        final cancelled = updated;
        setState(() {
          _cancellingIds.remove(order.id);
          if (cancelled != null) {
            final index = _orders.indexWhere((row) => row.id == cancelled.id);
            if (index >= 0) _orders[index] = cancelled;
          }
        });
      }
    }
    if (!mounted || updated == null) return;
    _scheduleFillCheck();
    ref.invalidate(shopCatalogProvider);
    ScaffoldMessenger.maybeOf(context)?.showSnackBar(
      SnackBar(
        content: Text(context.tr('Order cancelled', 'အော်ဒါ ပယ်ဖျက်ပြီးပါပြီ')),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final total = _orders
        .where((order) => !order.isCancelledStatus)
        .fold<int>(0, (sum, order) => sum + order.totalMmk);
    return Column(
      children: [
        if (_orders.isNotEmpty) ...[
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 8),
            child: _OrdersHeader(count: _orders.length, totalMmk: total),
          ),
          _OrderFilterTabs(selected: _filter, onSelected: _selectFilter),
          const SizedBox(height: 4),
        ],
        Expanded(
          child: RefreshIndicator(
            onRefresh: () => _loadInitial(refresh: true),
            child: _buildBody(context),
          ),
        ),
      ],
    );
  }

  Widget _buildBody(BuildContext context) {
    if (_loadingInitial && _orders.isEmpty) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_initialError != null && _orders.isEmpty) {
      return ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(16),
        children: [
          FarmCard(
            padding: EdgeInsets.zero,
            child: FarmEmptyState(
              icon: Icons.cloud_off_outlined,
              title: context.tr(
                'Could not load your orders.',
                'သင့်အော်ဒါများကို မရယူနိုင်ပါ။',
              ),
              subtitle: context.tr(
                'Check your connection and try again.',
                'အင်တာနက် စစ်ဆေးပြီး ထပ်ကြိုးစားပါ။',
              ),
              actionLabel: context.tr('Try again', 'ထပ်စမ်းပါ'),
              onAction: _loadInitial,
            ),
          ),
        ],
      );
    }
    if (_orders.isEmpty) {
      return ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(16),
        children: [
          const SizedBox(height: 40),
          FarmCard(
            padding: EdgeInsets.zero,
            child: FarmEmptyState(
              icon: Icons.receipt_long_outlined,
              title: context.tr('No orders yet', 'အော်ဒါ မရှိသေးပါ'),
              subtitle: context.tr(
                'Products you buy from shops will appear here.',
                'ဆိုင်များမှ ဝယ်ယူသော ပစ္စည်းများကို ဤနေရာတွင် တွေ့နိုင်ပါသည်။',
              ),
              actionLabel: context.tr('Browse shops', 'ဆိုင်များ ကြည့်ရန်'),
              onAction: _goBrowse,
            ),
          ),
        ],
      );
    }

    final visible = [
      for (final order in _orders)
        if (_matchesOrderFilter(order, _filter)) order,
    ];
    final showFooter = _loadingMore || _loadMoreError != null;
    return ListView.separated(
      key: const Key('orders_list'),
      controller: _scrollController,
      physics: const AlwaysScrollableScrollPhysics(),
      scrollCacheExtent: const ScrollCacheExtent.pixels(600),
      addAutomaticKeepAlives: false,
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
      itemCount: visible.isEmpty
          ? 1 + (showFooter ? 1 : 0)
          : visible.length + (showFooter ? 1 : 0),
      separatorBuilder: (_, _) => const SizedBox(height: 10),
      itemBuilder: (context, index) {
        if (visible.isEmpty) {
          if (index == 0) return _FilterEmptyState(filter: _filter);
          return _buildFooter(context);
        }
        if (index >= visible.length) {
          return _buildFooter(context);
        }
        final order = visible[index];
        final shop = _shopById[order.shopId];
        final product = _productById[order.itemId];
        final cancelling = _cancellingIds.contains(order.id);
        return _OrderCard(
          order: order,
          product: product,
          shopName: shop?.name ?? order.shopId,
          cancelling: cancelling,
          onCancel: order.canCancel && !cancelling
              ? () => _confirmCancel(order)
              : null,
        );
      },
    );
  }

  Widget _buildFooter(BuildContext context) {
    final colors = context.appColors;
    if (_loadMoreError != null) {
      return Padding(
        padding: const EdgeInsets.only(top: 4, bottom: 8),
        child: Column(
          children: [
            Text(
              context.tr(
                'Could not load more orders.',
                'နောက်ထပ် အော်ဒါများ မရယူနိုင်ပါ။',
              ),
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodySmall
                  ?.copyWith(color: colors.textMuted),
            ),
            const SizedBox(height: 4),
            TextButton(
              key: const Key('orders_load_more_retry'),
              onPressed: () => _loadMore(retry: true),
              child: Text(context.tr('Try again', 'ထပ်စမ်းပါ')),
            ),
          ],
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 16),
      child: Center(
        child: SizedBox.square(
          key: const Key('orders_load_more_indicator'),
          dimension: 24,
          child: CircularProgressIndicator(
            strokeWidth: 2.4,
            color: colors.brandStrong,
          ),
        ),
      ),
    );
  }
}

class _OrdersHeader extends StatelessWidget {
  const _OrdersHeader({required this.count, required this.totalMmk});
  final int count;
  final int totalMmk;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    return FarmGlassSurface(
      key: const Key('orders_summary_header'),
      radius: FarmLayout.radiusHero,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      child: Row(
        children: [
          FarmIconBadge(
            icon: Icons.receipt_long_outlined,
            size: 36,
            iconSize: 18,
            radius: 10,
            background: colors.brandTint,
            foreground: colors.brandStrong,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  context.tr(
                    '$count order${count == 1 ? '' : 's'}',
                    'အော်ဒါ $count ခု',
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.titleSmall?.copyWith(
                    color: colors.textMain,
                    fontSize: 14.5,
                    fontWeight: FontWeight.w700,
                    height: 1.2,
                  ),
                ),
                const SizedBox(height: 1),
                Text(
                  context.tr('Order history', 'အော်ဒါမှတ်တမ်း'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: colors.textMuted,
                    fontSize: 11.5,
                    height: 1.2,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                context.tr('Total', 'စုစုပေါင်း'),
                style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  color: colors.textMuted,
                  fontSize: 10.5,
                  fontWeight: FontWeight.w600,
                  height: 1.2,
                ),
              ),
              Text(
                formatMmk(totalMmk),
                maxLines: 1,
                style: Theme.of(context).textTheme.titleSmall?.copyWith(
                  color: colors.accentHarvest,
                  fontSize: 14.5,
                  fontWeight: FontWeight.w700,
                  height: 1.2,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _OrderFilterTabs extends StatelessWidget {
  const _OrderFilterTabs({required this.selected, required this.onSelected});

  final _OrderFilter selected;
  final ValueChanged<_OrderFilter> onSelected;

  @override
  Widget build(BuildContext context) {
    final tabs = <(_OrderFilter, String, Key)>[
      (
        _OrderFilter.all,
        context.tr('All', 'အားလုံး'),
        const Key('orders_filter_all'),
      ),
      (
        _OrderFilter.pending,
        context.tr('Pending', 'စောင့်ဆိုင်း'),
        const Key('orders_filter_pending'),
      ),
      (
        _OrderFilter.completed,
        context.tr('Completed', 'ပြီးစီး'),
        const Key('orders_filter_completed'),
      ),
      (
        _OrderFilter.cancelled,
        context.tr('Cancelled', 'ပယ်ဖျက်'),
        const Key('orders_filter_cancelled'),
      ),
    ];
    return Padding(
      key: const Key('orders_filter_tabs'),
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: SizedBox(
        width: double.infinity,
        child: Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            for (final tab in tabs)
              _OrderFilterTab(
                key: tab.$3,
                label: tab.$2,
                selected: selected == tab.$1,
                onTap: () => onSelected(tab.$1),
              ),
          ],
        ),
      ),
    );
  }
}

class _OrderFilterTab extends StatelessWidget {
  const _OrderFilterTab({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    return Semantics(
      button: true,
      selected: selected,
      child: Material(
        color: selected ? colors.brandStrong : colors.bgSurface,
        clipBehavior: Clip.antiAlias,
        shape: StadiumBorder(
          side: BorderSide(
            color: selected ? colors.brandStrong : colors.borderSubtle,
          ),
        ),
        child: InkWell(
          onTap: onTap,
          customBorder: const StadiumBorder(),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 44, minWidth: 44),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 13),
              child: Center(
                widthFactor: 1,
                child: Text(
                  label,
                  maxLines: 1,
                  style: TextStyle(
                    color: selected ? colors.onBrand : colors.textMain,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    height: 1.2,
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

class _FilterEmptyState extends StatelessWidget {
  const _FilterEmptyState({required this.filter});

  final _OrderFilter filter;

  String _title(BuildContext context) {
    switch (filter) {
      case _OrderFilter.pending:
        return context.tr(
          'No pending orders',
          'စောင့်ဆိုင်းနေသော အော်ဒါ မရှိပါ',
        );
      case _OrderFilter.completed:
        return context.tr('No completed orders', 'ပြီးစီးသော အော်ဒါ မရှိပါ');
      case _OrderFilter.cancelled:
        return context.tr('No cancelled orders', 'ပယ်ဖျက်ထားသော အော်ဒါ မရှိပါ');
      case _OrderFilter.all:
        return context.tr('No orders yet', 'အော်ဒါ မရှိသေးပါ');
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    return FarmCard(
      key: const Key('orders_filter_empty'),
      color: colors.matteCardSurface,
      borderColor: colors.borderSubtle,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
      radius: 16,
      blur: 0,
      glow: false,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.filter_alt_off_outlined,
            size: 24,
            color: colors.textMuted,
          ),
          const SizedBox(height: 8),
          Text(
            _title(context),
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.titleSmall?.copyWith(
              color: colors.textMain,
              fontSize: 13.5,
              fontWeight: FontWeight.w600,
              height: 1.25,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            context.tr(
              'Try another tab or pull to refresh.',
              'အခြားတက်ဘ်ကို စမ်းပါ သို့မဟုတ် အောက်သို့ဆွဲ၍ ပြန်လုပ်ပါ။',
            ),
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodySmall
                ?.copyWith(color: colors.textMuted, fontSize: 12, height: 1.35),
          ),
        ],
      ),
    );
  }
}

class _OrderCard extends StatelessWidget {
  const _OrderCard({
    required this.order,
    required this.product,
    required this.shopName,
    this.onCancel,
    this.cancelling = false,
  });

  final OrderRow order;
  final Product? product;
  final String shopName;
  final VoidCallback? onCancel;
  final bool cancelling;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final unit = product?.unit?.trim() ?? '';
    final created = order.createdAt == null
        ? null
        : DateTime.tryParse(order.createdAt!)?.toLocal();
    final dateLabel = created == null ? null : _formatDate(context, created);
    final status = _OrderStatusStyle.of(context, order.status);
    final thumbPx = (52 * MediaQuery.devicePixelRatioOf(context)).round();
    final mutedStyle = Theme.of(context).textTheme.bodySmall
        ?.copyWith(color: colors.textMuted, fontSize: 12, height: 1.2);
    final pillStyle = Theme.of(context).textTheme.labelSmall
        ?.copyWith(fontSize: 11, fontWeight: FontWeight.w600, height: 1.2);
    final quantityLabel = '${order.quantity} ×${unit.isEmpty ? '' : ' $unit'}';
    final phoneLabel = order.hasFarmerPhone
        ? order.farmerPhone!.trim()
        : context.tr('Phone not recorded', 'ဖုန်းနံပါတ် မမှတ်တမ်းတင်ရသေးပါ');

    return FarmCard(
      key: Key('order_card_${order.id}'),
      color: colors.matteCardSurface,
      borderColor: colors.borderSubtle,
      padding: const EdgeInsets.all(10),
      radius: 16,
      blur: 0,
      glow: false,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 52,
                height: 52,
                decoration: BoxDecoration(
                  color: colors.leafSurfaceAlt,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: colors.borderSubtle),
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(11),
                  child: AppwriteFileImage(
                    fileId: product?.imageFileId,
                    remoteUrl: product?.photoUrl,
                    cacheWidth: thumbPx,
                    cacheHeight: thumbPx,
                    placeholderIcon: Icons.inventory_2_outlined,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: Text(
                            product?.name ?? context.tr('Product', 'ပစ္စည်း'),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: Theme.of(context).textTheme.titleSmall
                                ?.copyWith(
                                  color: colors.textMain,
                                  fontSize: 15,
                                  fontWeight: FontWeight.w700,
                                  height: 1.2,
                                ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          formatMmk(order.totalMmk),
                          maxLines: 1,
                          style: Theme.of(context).textTheme.titleSmall
                              ?.copyWith(
                                color: colors.accentHarvest,
                                fontSize: 16.5,
                                fontWeight: FontWeight.w700,
                                height: 1.15,
                              ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 3),
                    Row(
                      children: [
                        Icon(
                          Icons.storefront_outlined,
                          size: 13,
                          color: colors.textMuted,
                        ),
                        const SizedBox(width: 3),
                        Expanded(
                          child: Text(
                            shopName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: mutedStyle?.copyWith(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Wrap(
                      spacing: 5,
                      runSpacing: 3,
                      children: [
                        FarmPill(
                          label: status.label,
                          foreground: status.foreground,
                          background: status.background,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 7,
                            vertical: 2.5,
                          ),
                          labelStyle: pillStyle?.copyWith(
                            color: status.foreground,
                          ),
                        ),
                        if (order.queued)
                          FarmPill(
                            label: context.tr('Pending sync', 'အော့ဖ်လိုင်း'),
                            icon: Icons.cloud_off_outlined,
                            foreground: colors.accentHarvest,
                            background: colors.accentHarvestTint,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 7,
                              vertical: 2.5,
                            ),
                            labelStyle: pillStyle?.copyWith(
                              color: colors.accentHarvest,
                            ),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 7),
          Wrap(
            spacing: 5,
            runSpacing: 4,
            children: [
              _OrderMetaItem(
                icon: Icons.inventory_2_outlined,
                text: quantityLabel,
                style: mutedStyle,
              ),
              if (dateLabel != null)
                _OrderMetaItem(
                  icon: Icons.schedule_rounded,
                  text: dateLabel,
                  style: mutedStyle,
                ),
              _OrderMetaItem(
                icon: Icons.phone_outlined,
                text: phoneLabel,
                style: mutedStyle,
              ),
            ],
          ),
          const SizedBox(height: 7),
          FarmOrderIdBlock(
            orderId: order.orderId,
            copyButtonKey: Key('copy_order_id_${order.id}'),
          ),
          if (order.canCancel) ...[
            const SizedBox(height: 6),
            Align(
              alignment: Alignment.centerRight,
              child: OutlinedButton.icon(
                key: Key('cancel_order_${order.id}'),
                onPressed: cancelling ? null : onCancel,
                style: OutlinedButton.styleFrom(
                  foregroundColor: Theme.of(context).colorScheme.error,
                  disabledForegroundColor: colors.textMuted,
                  backgroundColor: Theme.of(context).colorScheme.error
                      .withValues(alpha: 0.04),
                  side: BorderSide(
                    color: Theme.of(context).colorScheme.error
                        .withValues(alpha: cancelling ? 0.2 : 0.4),
                    width: 1,
                  ),
                  minimumSize: const Size(0, 44),
                  padding: const EdgeInsets.symmetric(horizontal: 11),
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  shape: const StadiumBorder(),
                ),
                icon: const Icon(Icons.close_rounded, size: 15),
                label: Text(
                  context.tr('Cancel order', 'အော်ဒါ ပယ်ဖျက်မည်'),
                  style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  String _formatDate(BuildContext context, DateTime date) {
    final material = MaterialLocalizations.of(context);
    return '${material.formatMediumDate(date)} · ${material.formatTimeOfDay(TimeOfDay.fromDateTime(date))}';
  }
}

class _OrderMetaItem extends StatelessWidget {
  const _OrderMetaItem({required this.icon, required this.text, this.style});

  final IconData icon;
  final String text;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) {
    final color = style?.color ?? context.appColors.textMuted;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 12.5, color: color),
        const SizedBox(width: 3),
        Text(text, maxLines: 1, overflow: TextOverflow.ellipsis, style: style),
      ],
    );
  }
}

class _CancelOrderDialog extends StatefulWidget {
  const _CancelOrderDialog({required this.order, required this.onConfirm});

  final OrderRow order;
  final Future<OrderRow> Function() onConfirm;

  @override
  State<_CancelOrderDialog> createState() => _CancelOrderDialogState();
}

class _CancelOrderDialogState extends State<_CancelOrderDialog> {
  bool _busy = false;
  String? _error;

  Future<void> _confirm() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final updated = await widget.onConfirm();
      if (!mounted) return;
      Navigator.of(context).pop(updated);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = _messageFor(error);
      });
    }
  }

  String _messageFor(Object error) {
    if (error is OrderException) {
      switch (error.code) {
        case 'offline':
          return context.tr(
            'You are offline. Connect to the internet to cancel this order.',
            'အင်တာနက်မရှိပါ။ အော်ဒါ ပယ်ဖျက်ရန် အင်တာနက် ချိတ်ဆက်ပါ။',
          );
        case 'not_cancellable':
          return context.tr(
            'Only pending orders can be cancelled.',
            'စောင့်ဆိုင်းဆဲ အော်ဒါများသာ ပယ်ဖျက်နိုင်ပါသည်။',
          );
        case 'not_owner':
          return context.tr(
            'You can only cancel your own orders.',
            'သင့်အော်ဒါများကိုသာ ပယ်ဖျက်နိုင်ပါသည်။',
          );
        case 'not_found':
          return context.tr(
            'This order no longer exists.',
            'ဤအော်ဒါ မရှိတော့ပါ။',
          );
        default:
          return error.message;
      }
    }
    return context.tr(
      'Could not cancel the order. Please try again.',
      'အော်ဒါကို မပယ်ဖျက်နိုင်ပါ။ ထပ်ကြိုးစားပါ။',
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final errorColor = Theme.of(context).colorScheme.error;
    return PopScope(
      canPop: !_busy,
      child: AlertDialog(
        key: const Key('cancel_order_dialog'),
        backgroundColor: colors.bgSurface,
        surfaceTintColor: Colors.transparent,
        insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
        titlePadding: const EdgeInsets.fromLTRB(20, 18, 20, 0),
        contentPadding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
        actionsPadding: const EdgeInsets.fromLTRB(14, 8, 14, 12),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: Text(
          context.tr('Cancel this order?', 'ဤအော်ဒါကို ပယ်ဖျက်မည်လား။'),
          style: Theme.of(context).textTheme.titleMedium?.copyWith(
            color: colors.textMain,
            fontSize: 16,
            fontWeight: FontWeight.w700,
          ),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              context.tr(
                'Reserved stock will be restored. This cannot be undone.',
                'သိမ်းဆည်းထားသော လက်ကျန်ကို ပြန်ထည့်ပေးပါမည်။ ပြန်ပြင်၍ မရနိုင်ပါ။',
              ),
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: colors.textMuted,
                fontSize: 13,
                height: 1.4,
              ),
            ),
            if (_error != null) ...[
              const SizedBox(height: 8),
              Text(
                _error!,
                key: const Key('cancel_order_error'),
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: errorColor,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ],
        ),
        actions: [
          OutlinedButton(
            key: const Key('keep_order_button'),
            onPressed: _busy ? null : () => Navigator.of(context).pop(),
            style: OutlinedButton.styleFrom(
              minimumSize: const Size(0, 44),
              padding: const EdgeInsets.symmetric(horizontal: 12),
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              textStyle: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
              ),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            child: Text(context.tr('Keep order', 'အော်ဒါ ချန်ထားမည်')),
          ),
          FilledButton(
            key: const Key('confirm_cancel_order_button'),
            onPressed: _busy ? null : _confirm,
            style: FilledButton.styleFrom(
              backgroundColor: errorColor,
              foregroundColor: Theme.of(context).colorScheme.onError,
              minimumSize: const Size(0, 44),
              padding: const EdgeInsets.symmetric(horizontal: 14),
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              textStyle: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
              ),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            child: _busy
                ? SizedBox.square(
                    dimension: 16,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Theme.of(context).colorScheme.onError,
                    ),
                  )
                : Text(context.tr('Cancel order', 'အော်ဒါ ပယ်ဖျက်မည်')),
          ),
        ],
      ),
    );
  }
}

class _OrderStatusStyle {
  const _OrderStatusStyle({
    required this.label,
    required this.background,
    required this.foreground,
  });

  final String label;
  final Color background;
  final Color foreground;

  static _OrderStatusStyle of(BuildContext context, String rawStatus) {
    final colors = context.appColors;
    final status = rawStatus.trim().toLowerCase();
    final isMy = context.isMyanmar;
    switch (status) {
      case 'completed':
      case 'delivered':
      case 'fulfilled':
      case 'confirmed':
        return _OrderStatusStyle(
          label: status == 'confirmed'
              ? context.tr('Confirmed', 'အတည်ပြုပြီး')
              : context.tr('Completed', 'ပြီးစီး'),
          background: colors.brandTint,
          foreground: colors.brandStrong,
        );
      case 'cancelled':
      case 'canceled':
      case 'rejected':
        return _OrderStatusStyle(
          label: context.tr('Cancelled', 'ပယ်ဖျက်'),
          background: Theme.of(context).colorScheme.errorContainer,
          foreground: Theme.of(context).colorScheme.error,
        );
      case 'pending':
      case '':
        return _OrderStatusStyle(
          label: isMy ? 'စောင့်ဆိုင်းနေသည်' : 'Pending',
          background: colors.accentHarvestTint,
          foreground: colors.accentHarvest,
        );
      default:
        return _OrderStatusStyle(
          label: rawStatus.trim().isEmpty ? '—' : rawStatus.trim(),
          background: colors.accentInfoTint,
          foreground: colors.accentInfo,
        );
    }
  }
}

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/i18n/l10n_ext.dart';
import '../../core/services/auth/session_provider.dart';
import '../../core/services/disease/disease_data_service.dart';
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
      body: _OrdersBody(key: ValueKey(userId), userId: userId),
    );
  }
}

class _OrdersBody extends ConsumerStatefulWidget {
  const _OrdersBody({super.key, required this.userId});
  final String userId;

  @override
  ConsumerState<_OrdersBody> createState() => _OrdersBodyState();
}

class _OrdersBodyState extends ConsumerState<_OrdersBody> {
  static const int _pageSize = 20;
  final ScrollController _scrollController = ScrollController();

  final List<OrderRow> _orders = [];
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

  @override
  Widget build(BuildContext context) {
    return RefreshIndicator(
      onRefresh: () => _loadInitial(refresh: true),
      child: _buildBody(context),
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

    final total = _orders.fold<int>(0, (sum, order) => sum + order.totalMmk);
    final showFooter = _loadingMore || _loadMoreError != null;
    return ListView.separated(
      key: const Key('orders_list'),
      controller: _scrollController,
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
      itemCount: _orders.length + 1 + (showFooter ? 1 : 0),
      separatorBuilder: (_, _) => const SizedBox(height: 10),
      itemBuilder: (context, index) {
        if (index == 0) {
          return _OrdersHeader(count: _orders.length, totalMmk: total);
        }
        if (index > _orders.length) {
          return _buildFooter(context);
        }
        final order = _orders[index - 1];
        final shop = _shopById[order.shopId];
        final product = _productById[order.itemId];
        return _OrderCard(
          order: order,
          product: product,
          shopName: shop?.name ?? order.shopId,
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
            color: colors.brandPrimary,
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
    return FarmCard(
      color: colors.leafMist50,
      borderColor: colors.borderSubtle,
      radius: FarmLayout.radiusHero,
      padding: const EdgeInsets.all(14),
      child: Row(
        children: [
          FarmIconBadge(
            icon: Icons.receipt_long_outlined,
            size: 40,
            iconSize: 20,
            radius: 12,
            background: colors.brandTint,
            foreground: colors.brandPrimary,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  context.tr(
                    '$count order${count == 1 ? '' : 's'}',
                    'အော်ဒါ $count ခု',
                  ),
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    color: colors.textMain,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                Text(
                  context.tr('Order history', 'အော်ဒါမှတ်တမ်း'),
                  style: Theme.of(context).textTheme.bodySmall
                      ?.copyWith(color: colors.textMuted),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                context.tr('Total', 'စုစုပေါင်း'),
                style: Theme.of(context).textTheme.labelSmall
                    ?.copyWith(color: colors.textMuted),
              ),
              Text(
                formatMmk(totalMmk),
                style: Theme.of(context).textTheme.titleSmall?.copyWith(
                  color: colors.accentHarvest,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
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
  });

  final OrderRow order;
  final Product? product;
  final String shopName;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final unit = product?.unit?.trim() ?? '';
    final created = order.createdAt == null
        ? null
        : DateTime.tryParse(order.createdAt!)?.toLocal();
    final dateLabel = created == null ? null : _formatDate(context, created);
    final status = _OrderStatusStyle.of(context, order.status);

    return FarmCard(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(14),
                child: SizedBox.square(
                  dimension: 64,
                  child: AppwriteFileImage(
                    fileId: product?.imageFileId,
                    remoteUrl: product?.photoUrl,
                    placeholderIcon: Icons.inventory_2_outlined,
                  ),
                ),
              ),
              const SizedBox(width: 12),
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
                            style: Theme.of(context).textTheme.titleSmall,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            FarmPill(
                              label: status.label,
                              foreground: status.foreground,
                              background: status.background,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 9,
                                vertical: 4,
                              ),
                            ),
                            if (order.queued) ...[
                              const SizedBox(height: 4),
                              FarmPill(
                                label: context.tr(
                                  'Pending sync',
                                  'အော့ဖ်လိုင်း',
                                ),
                                icon: Icons.cloud_off_outlined,
                                foreground: colors.accentHarvest,
                                background: colors.accentHarvestTint,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 9,
                                  vertical: 4,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    FarmInfoRow(
                      icon: Icons.storefront_outlined,
                      text: shopName,
                      iconSize: 14,
                      gap: 4,
                      textStyle: Theme.of(context).textTheme.bodySmall
                          ?.copyWith(color: colors.textMuted),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            [
                              '${order.quantity} ×',
                              if (unit.isNotEmpty) unit,
                              if (dateLabel != null) '• $dateLabel',
                            ].join(' '),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: Theme.of(context).textTheme.bodySmall
                                ?.copyWith(color: colors.textMuted),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          formatMmk(order.totalMmk),
                          style: Theme.of(context).textTheme.titleSmall
                              ?.copyWith(
                                color: colors.accentHarvest,
                                fontWeight: FontWeight.w600,
                              ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
          const Divider(height: 20),
          Row(
            children: [
              Icon(Icons.phone_outlined, size: 14, color: colors.textMuted),
              const SizedBox(width: 4),
              Expanded(
                child: Text(
                  order.hasFarmerPhone
                      ? order.farmerPhone!.trim()
                      : context.tr(
                          'Phone not recorded',
                          'ဖုန်းနံပါတ် မမှတ်တမ်းတင်ရသေးပါ',
                        ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.bodySmall
                      ?.copyWith(color: colors.textMuted),
                ),
              ),
              if (order.orderId.trim().isNotEmpty) ...[
                const SizedBox(width: 8),
                Flexible(
                  child: Text(
                    order.orderId.trim(),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.right,
                    style: Theme.of(context).textTheme.labelSmall
                        ?.copyWith(color: colors.textMuted),
                  ),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }

  String _formatDate(BuildContext context, DateTime date) {
    final material = MaterialLocalizations.of(context);
    return '${material.formatMediumDate(date)} · ${material.formatTimeOfDay(TimeOfDay.fromDateTime(date))}';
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
          foreground: colors.brandPrimary,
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

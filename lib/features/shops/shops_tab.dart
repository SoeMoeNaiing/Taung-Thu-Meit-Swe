import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/i18n/l10n_ext.dart';
import '../../core/services/disease/disease_data_service.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/appwrite_file_image.dart';
import '../../core/widgets/product_buy_sheet.dart';
import '../../core/services/shops/shop_catalog.dart';
import 'widgets/nearby_shops_strip.dart';
import 'widgets/shops_weather_banner.dart';

enum _CatalogMode { products, shops }

enum _ProductSort { recommended, priceLow, priceHigh }

class ShopsTab extends ConsumerStatefulWidget {
  const ShopsTab({super.key});

  @override
  ConsumerState<ShopsTab> createState() => _ShopsTabState();
}

class _ShopsTabState extends ConsumerState<ShopsTab> {
  final _searchController = TextEditingController();
  _CatalogMode _mode = _CatalogMode.products;
  _ProductSort _sort = _ProductSort.recommended;
  String? _category;
  String? _area;
  bool _inStockOnly = false;

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _refresh() async {
    ref.invalidate(shopCatalogProvider);
    await ref
        .read(shopCatalogProvider.future)
        .then<void>((_) {}, onError: (_) {});
  }

  Future<void> _buy(Product product) async {
    final catalog = ref.read(shopCatalogProvider).value;
    final shopId = product.shopId;
    final shop = shopId == null ? null : catalog?.shopById[shopId];
    if (shop == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            context.tr(
              'Shop details are unavailable for this product.',
              'ဤပစ္စည်းအတွက် ဆိုင်အချက်အလက် မရနိုင်ပါ။',
            ),
          ),
        ),
      );
      return;
    }
    final placed = await showProductBuySheet(
      context,
      product: product,
      shop: shop,
    );
    if (!mounted || placed != true) return;
    ref.invalidate(shopCatalogProvider);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          context.tr('Order placed successfully', 'အော်ဒါ တင်ပြီးပါပြီ'),
        ),
      ),
    );
  }

  void _openProduct(Product product) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _ProductDetailSheet(product: product),
    );
  }

  void _openShop(Shop shop) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _ShopDetailSheet(shop: shop),
    );
  }

  void _clearFilters() {
    setState(() {
      _searchController.clear();
      _category = null;
      _area = null;
      _inStockOnly = false;
      _sort = _ProductSort.recommended;
    });
  }

  bool get _hasActiveFilters =>
      _category != null ||
      _area != null ||
      _inStockOnly ||
      _sort != _ProductSort.recommended;

  int get _activeFilterCount {
    if (_mode == _CatalogMode.products) {
      return (_category != null ? 1 : 0) +
          (_inStockOnly ? 1 : 0) +
          (_sort != _ProductSort.recommended ? 1 : 0);
    }
    return _area != null ? 1 : 0;
  }

  Future<void> _openFilters(ShopCatalog catalog) async {
    final result = await showModalBottomSheet<_FilterSelection>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _FiltersSheet(
        mode: _mode,
        catalog: catalog,
        category: _category,
        area: _area,
        inStockOnly: _inStockOnly,
        sort: _sort,
      ),
    );
    if (!mounted || result == null) return;
    setState(() {
      _category = result.category;
      _area = result.area;
      _inStockOnly = result.inStockOnly;
      _sort = result.sort;
    });
  }

  List<Widget> _activeFilterChips(BuildContext context) {
    final chips = <Widget>[];
    if (_mode == _CatalogMode.products) {
      if (_inStockOnly) {
        chips.add(
          _summaryChip(
            context,
            context.tr('In stock', 'လက်ကျန်ရှိ'),
            () => setState(() => _inStockOnly = false),
          ),
        );
      }
      if (_category != null) {
        chips.add(
          _summaryChip(
            context,
            _category!,
            () => setState(() => _category = null),
          ),
        );
      }
      if (_sort != _ProductSort.recommended) {
        chips.add(
          _summaryChip(
            context,
            _sortLabel(context, _sort),
            () => setState(() => _sort = _ProductSort.recommended),
          ),
        );
      }
    } else if (_area != null) {
      chips.add(
        _summaryChip(context, _area!, () => setState(() => _area = null)),
      );
    }
    return chips;
  }

  Widget _summaryChip(
    BuildContext context,
    String label,
    VoidCallback onDeleted,
  ) {
    return InputChip(
      label: Text(label),
      onDeleted: onDeleted,
      deleteIcon: const Icon(Icons.close, size: 15),
      visualDensity: VisualDensity.compact,
      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
      labelStyle: Theme.of(context).textTheme.labelSmall,
      backgroundColor: context.appColors.brandTint,
      side: BorderSide.none,
    );
  }

  String _sortLabel(BuildContext context, _ProductSort sort) {
    return switch (sort) {
      _ProductSort.recommended => context.tr('Recommended', 'အကြံပြုအစီအစဉ်'),
      _ProductSort.priceLow => context.tr(
        'Price: low to high',
        'ဈေးနှုန်း: နည်းမှများ',
      ),
      _ProductSort.priceHigh => context.tr(
        'Price: high to low',
        'ဈေးနှုန်း: များမှနည်း',
      ),
    };
  }

  void _setMode(_CatalogMode mode) {
    if (_mode == mode) return;
    setState(() {
      _mode = mode;
      _searchController.clear();
      _category = null;
      _area = null;
      _inStockOnly = false;
      _sort = _ProductSort.recommended;
    });
  }

  Widget _buildModeToggle(BuildContext context, ShopCatalog? catalog) {
    return Row(
      children: [
        Expanded(
          child: _ModeButton(
            buttonKey: const Key('shops_mode_products'),
            icon: Icons.inventory_2_outlined,
            label: catalog == null
                ? context.tr('Products', 'ပစ္စည်းများ')
                : context.tr(
                    'Products (${catalog.products.length})',
                    'ပစ္စည်းများ (${catalog.products.length})',
                  ),
            selected: _mode == _CatalogMode.products,
            onTap: () => _setMode(_CatalogMode.products),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: _ModeButton(
            buttonKey: const Key('shops_mode_shops'),
            icon: Icons.storefront_outlined,
            label: catalog == null
                ? context.tr('Shops', 'ဆိုင်များ')
                : context.tr(
                    'Shops (${catalog.shops.length})',
                    'ဆိုင်များ (${catalog.shops.length})',
                  ),
            selected: _mode == _CatalogMode.shops,
            onTap: () => _setMode(_CatalogMode.shops),
          ),
        ),
      ],
    );
  }

  List<Product> _filterProducts(ShopCatalog catalog) {
    final query = _searchController.text.trim().toLowerCase();
    final shops = catalog.shopById;
    final items = catalog.products.where((p) {
      if (_inStockOnly && !p.isOrderable) return false;
      if (_category != null && (p.category ?? '').trim() != _category) {
        return false;
      }
      if (query.isNotEmpty) {
        final shopName = shops[p.shopId]?.name ?? '';
        final hay = [
          p.name,
          p.description ?? '',
          p.category ?? '',
          p.searchText ?? '',
          shopName,
        ].join(' ').toLowerCase();
        if (!hay.contains(query)) return false;
      }
      return true;
    }).toList();

    int compareRecommended(Product a, Product b) {
      final stock = (b.isOrderable ? 1 : 0).compareTo(a.isOrderable ? 1 : 0);
      if (stock != 0) return stock;
      final category = (a.category ?? '').compareTo(b.category ?? '');
      if (category != 0) return category;
      return a.name.compareTo(b.name);
    }

    items.sort((a, b) {
      switch (_sort) {
        case _ProductSort.priceLow:
          return (a.price ?? double.infinity).compareTo(
            b.price ?? double.infinity,
          );
        case _ProductSort.priceHigh:
          return (b.price ?? -1).compareTo(a.price ?? -1);
        case _ProductSort.recommended:
          return compareRecommended(a, b);
      }
    });
    return items;
  }

  List<Shop> _filterShops(ShopCatalog catalog) {
    final query = _searchController.text.trim().toLowerCase();
    final items = catalog.shops.where((s) {
      if (_area != null) {
        final places = [s.township, s.city].whereType<String>();
        if (!places.any((p) => p.trim() == _area)) return false;
      }
      if (query.isNotEmpty) {
        final hay = [
          s.name,
          s.ownerName ?? '',
          s.address ?? '',
          s.township ?? '',
          s.city ?? '',
          s.village ?? '',
        ].join(' ').toLowerCase();
        if (!hay.contains(query)) return false;
      }
      return true;
    }).toList();
    items.sort((a, b) {
      final ac = catalog.productsForShop(a.id).length;
      final bc = catalog.productsForShop(b.id).length;
      if (ac != bc) return bc.compareTo(ac);
      return a.name.compareTo(b.name);
    });
    return items;
  }

  @override
  Widget build(BuildContext context) {
    final catalogAsync = ref.watch(shopCatalogProvider);
    final colors = context.appColors;
    final catalog = catalogAsync.value;
    final isRefreshing = catalogAsync.isLoading && catalog != null;

    return RefreshIndicator(
      onRefresh: _refresh,
      child: CustomScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        slivers: [
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
            sliver: SliverToBoxAdapter(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          context.tr(
                            'Farm shops & products',
                            'လယ်ယာဆိုင်များနှင့် ပစ္စည်းများ',
                          ),
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                      ),
                      const SizedBox(width: 8),
                      OutlinedButton.icon(
                        key: const Key('open_orders_button'),
                        onPressed: () => context.push('/orders'),
                        style: OutlinedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 8,
                          ),
                          minimumSize: const Size(0, 42),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
                        icon: const Icon(Icons.receipt_long_outlined, size: 18),
                        label: Text(
                          context.tr('My orders', 'အော်ဒါများ'),
                          style: const TextStyle(fontSize: 13),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  const ShopsWeatherBanner(),
                  const SizedBox(height: 10),
                  _buildModeToggle(context, catalog),
                  const SizedBox(height: 10),
                  TextField(
                    controller: _searchController,
                    onChanged: (_) => setState(() {}),
                    textInputAction: TextInputAction.search,
                    decoration: InputDecoration(
                      hintText: _mode == _CatalogMode.products
                          ? context.tr(
                              'Search products or shops',
                              'ပစ္စည်း သို့မဟုတ် ဆိုင် ရှာရန်',
                            )
                          : context.tr(
                              'Search shops or towns',
                              'ဆိုင် သို့မဟုတ် မြို့ ရှာရန်',
                            ),
                      prefixIcon: const Icon(Icons.search),
                      suffixIcon: _searchController.text.isEmpty
                          ? null
                          : IconButton(
                              tooltip: context.tr(
                                'Clear search',
                                'ရှာဖွေမှု ရှင်းရန်',
                              ),
                              icon: const Icon(Icons.close),
                              onPressed: () {
                                setState(_searchController.clear);
                              },
                            ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      OutlinedButton.icon(
                        key: const Key('shops_filters_button'),
                        onPressed: catalog == null
                            ? null
                            : () => _openFilters(catalog),
                        style: OutlinedButton.styleFrom(
                          minimumSize: const Size(0, 48),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 10,
                          ),
                          side: BorderSide(
                            color: colors.brandPrimary.withValues(alpha: 0.35),
                            width: 1.2,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
                        icon: const Icon(Icons.tune_rounded, size: 20),
                        label: Text(
                          _activeFilterCount > 0
                              ? context.tr(
                                  'Filters ($_activeFilterCount)',
                                  'စစ်ထုတ်မှုများ ($_activeFilterCount)',
                                )
                              : context.tr('Filters', 'စစ်ထုတ်မှုများ'),
                          style: const TextStyle(fontSize: 14),
                        ),
                      ),
                      if (_hasActiveFilters)
                        TextButton(
                          key: const Key('clear_filters_button'),
                          onPressed: _clearFilters,
                          style: TextButton.styleFrom(
                            minimumSize: const Size(0, 44),
                            padding: const EdgeInsets.symmetric(horizontal: 10),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                          child: Text(
                            context.tr('Clear', 'ရှင်းမည်'),
                            style: const TextStyle(fontSize: 14),
                          ),
                        ),
                    ],
                  ),
                  if (_hasActiveFilters) ...[
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      children: _activeFilterChips(context),
                    ),
                  ],
                  const SizedBox(height: 12),
                  NearbyShopsStrip(onShopTap: (item) => _openShop(item.shop)),
                  const SizedBox(height: 4),
                  if (isRefreshing) ...[
                    const SizedBox(height: 8),
                    const LinearProgressIndicator(minHeight: 2),
                  ],
                ],
              ),
            ),
          ),
          ..._buildBody(context, colors, catalogAsync),
        ],
      ),
    );
  }

  List<Widget> _buildBody(
    BuildContext context,
    AppColors colors,
    AsyncValue<ShopCatalog> catalogAsync,
  ) {
    final catalog = catalogAsync.value;
    if (catalog == null) {
      if (catalogAsync.hasError) {
        return [
          SliverFillRemaining(
            hasScrollBody: false,
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Center(
                child: Card(
                  child: Padding(
                    padding: const EdgeInsets.all(20),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.cloud_off_outlined,
                          size: 42,
                          color: colors.textMuted,
                        ),
                        const SizedBox(height: 10),
                        Text(
                          context.tr(
                            'Could not load shops and products.',
                            'ဆိုင်များနှင့် ပစ္စည်းများကို မရယူနိုင်ပါ။',
                          ),
                          textAlign: TextAlign.center,
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                        const SizedBox(height: 6),
                        Text(
                          context.tr(
                            'Check your connection and try again.',
                            'အင်တာနက် စစ်ဆေးပြီး ထပ်ကြိုးစားပါ။',
                          ),
                          textAlign: TextAlign.center,
                          style: Theme.of(context).textTheme.bodySmall
                              ?.copyWith(color: colors.textMuted),
                        ),
                        const SizedBox(height: 14),
                        FilledButton.icon(
                          onPressed: () => ref.invalidate(shopCatalogProvider),
                          icon: const Icon(Icons.refresh),
                          label: Text(context.tr('Retry', 'ထပ်စမ်းပါ')),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ];
      }
      return [
        const SliverFillRemaining(
          hasScrollBody: false,
          child: Center(child: CircularProgressIndicator()),
        ),
      ];
    }

    if (_mode == _CatalogMode.products) {
      return _buildProducts(context, colors, catalog);
    }
    return _buildShops(context, colors, catalog);
  }

  List<Widget> _buildProducts(
    BuildContext context,
    AppColors colors,
    ShopCatalog catalog,
  ) {
    final categories = catalog.categories;
    if (_category != null && !categories.contains(_category)) {
      _category = null;
    }
    final items = _filterProducts(catalog);
    return [
      SliverPadding(
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 6),
        sliver: SliverToBoxAdapter(
          child: Text(
            context.tr(
              '${items.length} product${items.length == 1 ? '' : 's'}',
              'ပစ္စည်း ${items.length} မျိုး',
            ),
            style: Theme.of(context).textTheme.bodySmall
                ?.copyWith(color: colors.textMuted),
          ),
        ),
      ),
      if (items.isEmpty)
        SliverFillRemaining(
          hasScrollBody: false,
          child: _EmptyState(
            icon: Icons.search_off_rounded,
            title: context.tr(
              'No matching products',
              'ကိုက်ညီသော ပစ္စည်းမရှိပါ',
            ),
            subtitle: context.tr(
              'Try another search or clear the filters.',
              'အခြားရှာဖွေမှုဖြင့် စမ်းပါ သို့မဟုတ် စစ်ထုတ်မှုများ ရှင်းပါ။',
            ),
            actionLabel: context.tr('Clear filters', 'စစ်ထုတ်မှု ရှင်းမည်'),
            onAction: _clearFilters,
          ),
        )
      else
        SliverLayoutBuilder(
          builder: (context, constraints) {
            final width = constraints.crossAxisExtent;
            if (width < 720) {
              return SliverPadding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 28),
                sliver: SliverList.separated(
                  itemCount: items.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 12),
                  itemBuilder: (context, index) {
                    final product = items[index];
                    final shop = product.shopId == null
                        ? null
                        : catalog.shopById[product.shopId];
                    return _ProductListCard(
                      product: product,
                      shop: shop,
                      onTap: () => _openProduct(product),
                      onBuy: product.isOrderable ? () => _buy(product) : null,
                    );
                  },
                ),
              );
            }
            final columns = width >= 1100
                ? 4
                : width >= 860
                ? 3
                : 2;
            return SliverPadding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 28),
              sliver: SliverGrid(
                gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: columns,
                  crossAxisSpacing: 12,
                  mainAxisSpacing: 12,
                  mainAxisExtent: 350,
                ),
                delegate: SliverChildBuilderDelegate((context, index) {
                  final product = items[index];
                  final shop = product.shopId == null
                      ? null
                      : catalog.shopById[product.shopId];
                  return _ProductGridCard(
                    product: product,
                    shop: shop,
                    onTap: () => _openProduct(product),
                    onBuy: product.isOrderable ? () => _buy(product) : null,
                  );
                }, childCount: items.length),
              ),
            );
          },
        ),
    ];
  }

  List<Widget> _buildShops(
    BuildContext context,
    AppColors colors,
    ShopCatalog catalog,
  ) {
    final shops = _filterShops(catalog);
    return [
      SliverPadding(
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 8),
        sliver: SliverToBoxAdapter(
          child: Text(
            context.tr(
              '${shops.length} shop${shops.length == 1 ? '' : 's'}',
              'ဆိုင် ${shops.length} ဆိုင်',
            ),
            style: Theme.of(context).textTheme.bodySmall
                ?.copyWith(color: colors.textMuted),
          ),
        ),
      ),
      if (shops.isEmpty)
        SliverFillRemaining(
          hasScrollBody: false,
          child: _EmptyState(
            icon: Icons.store_mall_directory_outlined,
            title: context.tr('No matching shops', 'ကိုက်ညီသော ဆိုင်မရှိပါ'),
            subtitle: context.tr(
              'Try another area or clear the filters.',
              'အခြားဒေသ ရွေးပါ သို့မဟုတ် စစ်ထုတ်မှုများ ရှင်းပါ။',
            ),
            actionLabel: context.tr('Clear filters', 'စစ်ထုတ်မှု ရှင်းမည်'),
            onAction: _clearFilters,
          ),
        )
      else
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 28),
          sliver: SliverList.separated(
            itemCount: shops.length,
            separatorBuilder: (_, _) => const SizedBox(height: 12),
            itemBuilder: (context, index) {
              final shop = shops[index];
              final products = catalog.productsForShop(shop.id);
              return _ShopCard(
                shop: shop,
                products: products,
                onTap: () => _openShop(shop),
              );
            },
          ),
        ),
    ];
  }
}

// ─── Mode toggle ─────────────────────────────────────────

class _ModeButton extends StatelessWidget {
  const _ModeButton({
    required this.buttonKey,
    required this.icon,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final Key buttonKey;
  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final foreground = selected ? Colors.white : colors.brandPrimary;
    return Semantics(
      button: true,
      selected: selected,
      child: Material(
        key: buttonKey,
        color: selected ? colors.brandPrimary : colors.bgSurface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(
            color: selected ? colors.brandPrimary : colors.borderSubtle,
            width: selected ? 1.5 : 1.2,
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 54),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(icon, size: 20, color: foreground),
                  const SizedBox(width: 6),
                  Flexible(
                    child: Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.labelLarge?.copyWith(
                        color: foreground,
                        fontWeight: selected
                            ? FontWeight.w600
                            : FontWeight.w500,
                        fontSize: 13.5,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// ─── Product card (single column on phones) ───────────────

class _ProductListCard extends StatelessWidget {
  const _ProductListCard({
    required this.product,
    required this.shop,
    required this.onTap,
    required this.onBuy,
  });

  final Product product;
  final Shop? shop;
  final VoidCallback onTap;
  final VoidCallback? onBuy;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final unit = product.unit?.trim() ?? '';
    final stock = product.stock;
    final category = (product.category ?? '').trim();
    final available = product.isOrderable;

    return Card(
      key: Key('product_card_${product.id}'),
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            InkWell(
              onTap: onTap,
              borderRadius: BorderRadius.circular(12),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(14),
                    child: SizedBox.square(
                      dimension: 96,
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          AppwriteFileImage(
                            fileId: product.imageFileId,
                            remoteUrl: product.photoUrl,
                            placeholderIcon: Icons.inventory_2_outlined,
                          ),
                          if (!available)
                            Container(
                              color: Colors.black.withValues(alpha: 0.45),
                              alignment: Alignment.center,
                              padding: const EdgeInsets.all(4),
                              child: Text(
                                product.isOutOfStock
                                    ? context.tr('Out of stock', 'လက်ကျန်မရှိ')
                                    : context.tr('Unavailable', 'မရနိုင်ပါ'),
                                textAlign: TextAlign.center,
                                style: Theme.of(context).textTheme.labelSmall
                                    ?.copyWith(
                                      color: Colors.white,
                                      fontWeight: FontWeight.w600,
                                    ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (category.isNotEmpty) ...[
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: colors.brandTint,
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              category,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: Theme.of(context).textTheme.labelSmall
                                  ?.copyWith(
                                    color: colors.brandPrimary,
                                    fontWeight: FontWeight.w600,
                                  ),
                            ),
                          ),
                          const SizedBox(height: 5),
                        ],
                        Text(
                          product.name,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                        const SizedBox(height: 4),
                        Row(
                          children: [
                            Icon(
                              Icons.storefront_outlined,
                              size: 14,
                              color: colors.textMuted,
                            ),
                            const SizedBox(width: 4),
                            Expanded(
                              child: Text(
                                shop?.name ??
                                    context.tr(
                                      'Shop unavailable',
                                      'ဆိုင်မရှိပါ',
                                    ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: Theme.of(context).textTheme.bodySmall
                                    ?.copyWith(color: colors.textMuted),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Wrap(
                          spacing: 8,
                          runSpacing: 4,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Text(
                              formatMmk(product.price ?? 0),
                              style: Theme.of(context).textTheme.titleMedium
                                  ?.copyWith(
                                    color: colors.accentInfo,
                                    fontWeight: FontWeight.w600,
                                  ),
                            ),
                            Text(
                              stock != null && stock > 0
                                  ? (unit.isEmpty
                                        ? context.tr(
                                            '$stock in stock',
                                            'လက်ကျန် $stock',
                                          )
                                        : context.tr(
                                            '$stock $unit in stock',
                                            'လက်ကျန် $stock $unit',
                                          ))
                                  : context.tr(
                                      product.isOutOfStock
                                          ? 'Out of stock'
                                          : 'Available',
                                      product.isOutOfStock
                                          ? 'လက်ကျန်မရှိ'
                                          : 'ရနိုင်သည်',
                                    ),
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
            ),
            const SizedBox(height: 10),
            SizedBox(
              height: 48,
              child: FilledButton.icon(
                key: Key('buy_product_${product.id}'),
                onPressed: onBuy,
                style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(48),
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                icon: const Icon(Icons.shopping_bag_outlined, size: 20),
                label: Text(
                  available
                      ? context.tr('Buy now', 'ယခုဝယ်မည်')
                      : context.tr('Unavailable', 'မရနိုင်ပါ'),
                  style: const TextStyle(fontSize: 14.5),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ─── Product grid card ───────────────────────────────────

class _ProductGridCard extends StatelessWidget {
  const _ProductGridCard({
    required this.product,
    required this.shop,
    required this.onTap,
    required this.onBuy,
  });

  final Product product;
  final Shop? shop;
  final VoidCallback onTap;
  final VoidCallback? onBuy;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final unit = product.unit?.trim() ?? '';
    final stock = product.stock;
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(
              height: 140,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  AppwriteFileImage(
                    fileId: product.imageFileId,
                    remoteUrl: product.photoUrl,
                    placeholderIcon: Icons.inventory_2_outlined,
                  ),
                  if (!product.isOrderable)
                    Container(
                      color: Colors.black.withValues(alpha: 0.42),
                      alignment: Alignment.center,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 5,
                        ),
                        decoration: BoxDecoration(
                          color: colors.bgSurface,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Text(
                          product.isOutOfStock
                              ? context.tr('Out of stock', 'လက်ကျန်မရှိ')
                              : context.tr('Unavailable', 'မရနိုင်ပါ'),
                          style: Theme.of(context).textTheme.labelSmall
                              ?.copyWith(
                                color: colors.textMain,
                                fontWeight: FontWeight.w600,
                              ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if ((product.category ?? '').trim().isNotEmpty)
                      Text(
                        product.category!.trim(),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.labelSmall?.copyWith(
                          color: colors.brandPrimary,
                          fontWeight: FontWeight.w600,
                          fontSize: 12,
                          height: 1.25,
                        ),
                      ),
                    const SizedBox(height: 2),
                    Expanded(
                      child: Text(
                        product.name,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.titleSmall
                            ?.copyWith(fontSize: 15, height: 1.3),
                      ),
                    ),
                    Row(
                      children: [
                        Icon(
                          Icons.storefront_outlined,
                          size: 14,
                          color: colors.textMuted,
                        ),
                        const SizedBox(width: 4),
                        Expanded(
                          child: Text(
                            shop?.name ??
                                context.tr('Shop unavailable', 'ဆိုင်မရှိပါ'),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: Theme.of(context).textTheme.bodySmall
                                ?.copyWith(
                                  color: colors.textMuted,
                                  fontSize: 12,
                                  height: 1.2,
                                ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Expanded(
                          child: Text(
                            formatMmk(product.price ?? 0),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: Theme.of(context).textTheme.titleSmall
                                ?.copyWith(
                                  color: colors.accentInfo,
                                  fontSize: 15,
                                  fontWeight: FontWeight.w600,
                                  height: 1.2,
                                ),
                          ),
                        ),
                        if (stock != null && stock > 0)
                          Text(
                            unit.isEmpty ? '$stock' : '$stock $unit',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: Theme.of(context).textTheme.labelSmall
                                ?.copyWith(
                                  color: colors.textMuted,
                                  fontSize: 11.5,
                                  height: 1.2,
                                ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    SizedBox(
                      height: 46,
                      child: FilledButton.icon(
                        key: Key('buy_product_${product.id}'),
                        onPressed: onBuy,
                        style: FilledButton.styleFrom(
                          minimumSize: const Size.fromHeight(46),
                          padding: const EdgeInsets.symmetric(horizontal: 8),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
                        icon: const Icon(Icons.shopping_bag_outlined, size: 18),
                        label: Text(
                          context.tr('Buy now', 'ယခုဝယ်မည်'),
                          style: const TextStyle(fontSize: 14),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ─── Shop card ───────────────────────────────────────────

class _ShopCard extends StatelessWidget {
  const _ShopCard({
    required this.shop,
    required this.products,
    required this.onTap,
  });

  final Shop shop;
  final List<Product> products;
  final VoidCallback onTap;

  Future<void> _copyPhone(BuildContext context) async {
    final phone = (shop.phone ?? '').trim();
    if (phone.isEmpty) return;
    await Clipboard.setData(ClipboardData(text: phone));
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          context.tr('Phone number copied', 'ဖုန်းနံပါတ် ကူးယူပြီးပါပြီ'),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final address = shop.displayAddress.isNotEmpty
        ? shop.displayAddress
        : (shop.address ?? '').trim();
    final owner = (shop.ownerName ?? '').trim();
    final phone = (shop.phone ?? '').trim();
    final inStockCount = products.where((p) => p.isOrderable).length;

    return Card(
      key: Key('shop_card_${shop.id}'),
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(14),
                  child: SizedBox.square(
                    dimension: 64,
                    child: AppwriteFileImage(
                      fileId: shop.logoFileId,
                      remoteUrl: shop.photoUrl,
                      placeholderIcon: Icons.storefront_outlined,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        shop.name,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      if (address.isNotEmpty) ...[
                        const SizedBox(height: 3),
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Padding(
                              padding: const EdgeInsets.only(top: 1),
                              child: Icon(
                                Icons.location_on_outlined,
                                size: 14,
                                color: colors.textMuted,
                              ),
                            ),
                            const SizedBox(width: 3),
                            Expanded(
                              child: Text(
                                address,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: Theme.of(context).textTheme.bodySmall
                                    ?.copyWith(color: colors.textMuted),
                              ),
                            ),
                          ],
                        ),
                      ],
                      if (owner.isNotEmpty) ...[
                        const SizedBox(height: 2),
                        Text(
                          owner,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.bodySmall
                              ?.copyWith(color: colors.textMuted),
                        ),
                      ],
                      const SizedBox(height: 5),
                      Text(
                        products.isEmpty
                            ? context.tr(
                                'No products listed yet',
                                'ပစ္စည်းများ မတင်ရသေးပါ',
                              )
                            : context.tr(
                                '${products.length} items · $inStockCount in stock',
                                'ပစ္စည်း ${products.length} မျိုး · လက်ကျန်ရှိ $inStockCount',
                              ),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.labelSmall?.copyWith(
                          color: colors.brandPrimary,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            if (phone.isNotEmpty) ...[
              const SizedBox(height: 10),
              Material(
                color: colors.bgPage,
                borderRadius: BorderRadius.circular(12),
                child: InkWell(
                  onTap: () => _copyPhone(context),
                  borderRadius: BorderRadius.circular(12),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 9,
                    ),
                    child: Row(
                      children: [
                        Icon(
                          Icons.phone_outlined,
                          size: 18,
                          color: colors.brandPrimary,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            phone,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: Theme.of(context).textTheme.bodySmall
                                ?.copyWith(
                                  color: colors.textMain,
                                  fontWeight: FontWeight.w500,
                                ),
                          ),
                        ),
                        const SizedBox(width: 6),
                        Icon(
                          Icons.copy_rounded,
                          size: 16,
                          color: colors.textMuted,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
            const SizedBox(height: 10),
            SizedBox(
              height: 48,
              child: FilledButton.icon(
                key: Key('view_products_${shop.id}'),
                onPressed: onTap,
                style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(48),
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                icon: const Icon(Icons.storefront_outlined, size: 20),
                label: Text(
                  context.tr('View products', 'ပစ္စည်းများ ကြည့်မည်'),
                  style: const TextStyle(fontSize: 14.5),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _EmptyState extends StatelessWidget {
  const _EmptyState({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.actionLabel,
    required this.onAction,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final String actionLabel;
  final VoidCallback onAction;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 28, 24, 40),
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 62,
              height: 62,
              decoration: BoxDecoration(
                color: colors.brandTint,
                shape: BoxShape.circle,
              ),
              child: Icon(icon, size: 30, color: colors.brandPrimary),
            ),
            const SizedBox(height: 12),
            Text(
              title,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 4),
            Text(
              subtitle,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodySmall
                  ?.copyWith(color: colors.textMuted),
            ),
            const SizedBox(height: 12),
            OutlinedButton(onPressed: onAction, child: Text(actionLabel)),
          ],
        ),
      ),
    );
  }
}

// ─── Product detail sheet ────────────────────────────────

class _ProductDetailSheet extends ConsumerWidget {
  const _ProductDetailSheet({required this.product});
  final Product product;

  Future<void> _buy(
    BuildContext context,
    WidgetRef ref,
    Product latest,
    Shop shop,
  ) async {
    final placed = await showProductBuySheet(
      context,
      product: latest,
      shop: shop,
    );
    if (placed != true) return;
    ref.invalidate(shopCatalogProvider);
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            context.tr('Order placed successfully', 'အော်ဒါ တင်ပြီးပါပြီ'),
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.appColors;
    final catalog = ref.watch(shopCatalogProvider).value;
    final latest =
        catalog?.products.where((p) => p.id == product.id).firstOrNull ??
        product;
    final shop = latest.shopId == null
        ? null
        : catalog?.shopById[latest.shopId];
    final orderable = latest.isOrderable && shop != null;
    final unit = latest.unit?.trim() ?? '';

    return Container(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * 0.9,
      ),
      decoration: BoxDecoration(
        color: colors.bgSurface,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(26)),
        border: Border.all(color: colors.borderSubtle),
      ),
      child: SafeArea(
        top: false,
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Stack(
                children: [
                  AspectRatio(
                    aspectRatio: 16 / 10,
                    child: AppwriteFileImage(
                      fileId: latest.imageFileId,
                      remoteUrl: latest.photoUrl,
                      placeholderIcon: Icons.inventory_2_outlined,
                    ),
                  ),
                  Positioned(
                    top: 12,
                    right: 12,
                    child: Material(
                      color: colors.bgSurface.withValues(alpha: 0.92),
                      shape: const CircleBorder(),
                      child: IconButton(
                        tooltip: context.tr('Close', 'ပိတ်မည်'),
                        icon: const Icon(Icons.close),
                        onPressed: () => Navigator.of(context).pop(),
                      ),
                    ),
                  ),
                ],
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 16, 18, 20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if ((latest.category ?? '').trim().isNotEmpty)
                      Align(
                        alignment: Alignment.centerLeft,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: colors.brandTint,
                            borderRadius: BorderRadius.circular(9),
                          ),
                          child: Text(
                            latest.category!.trim(),
                            style: Theme.of(context).textTheme.labelSmall
                                ?.copyWith(
                                  color: colors.brandPrimary,
                                  fontWeight: FontWeight.w600,
                                ),
                          ),
                        ),
                      ),
                    const SizedBox(height: 8),
                    Text(
                      latest.name,
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                    if ((latest.description ?? '').trim().isNotEmpty) ...[
                      const SizedBox(height: 6),
                      Text(
                        latest.description!.trim(),
                        style: Theme.of(context).textTheme.bodyMedium
                            ?.copyWith(color: colors.textMuted),
                      ),
                    ],
                    const SizedBox(height: 14),
                    Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                context.tr('Price', 'ဈေးနှုန်း'),
                                style: Theme.of(context).textTheme.bodySmall
                                    ?.copyWith(color: colors.textMuted),
                              ),
                              Text(
                                formatMmk(latest.price ?? 0),
                                style: Theme.of(context).textTheme.titleLarge
                                    ?.copyWith(
                                      color: colors.accentInfo,
                                      fontWeight: FontWeight.w600,
                                    ),
                              ),
                            ],
                          ),
                        ),
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            Text(
                              context.tr('Stock', 'လက်ကျန်'),
                              style: Theme.of(context).textTheme.bodySmall
                                  ?.copyWith(color: colors.textMuted),
                            ),
                            Text(
                              latest.stock == null
                                  ? (orderable
                                        ? context.tr('Available', 'ရနိုင်သည်')
                                        : context.tr(
                                            'Unavailable',
                                            'မရနိုင်ပါ',
                                          ))
                                  : '${latest.stock}${unit.isEmpty ? '' : ' $unit'}',
                              style: Theme.of(context).textTheme.titleSmall
                                  ?.copyWith(
                                    color: orderable
                                        ? colors.brandPrimary
                                        : Theme.of(context).colorScheme.error,
                                  ),
                            ),
                          ],
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    if (shop != null) ...[
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: colors.bgPage,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: colors.borderSubtle),
                        ),
                        child: Row(
                          children: [
                            ClipRRect(
                              borderRadius: BorderRadius.circular(10),
                              child: SizedBox.square(
                                dimension: 42,
                                child: AppwriteFileImage(
                                  fileId: shop.logoFileId,
                                  remoteUrl: shop.photoUrl,
                                  placeholderIcon: Icons.storefront_outlined,
                                ),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    shop.name,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: Theme.of(context)
                                        .textTheme
                                        .titleSmall,
                                  ),
                                  if (shop.displayAddress.isNotEmpty)
                                    Text(
                                      shop.displayAddress,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: Theme.of(context)
                                          .textTheme
                                          .bodySmall
                                          ?.copyWith(color: colors.textMuted),
                                    ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 16),
                    ],
                    FilledButton.icon(
                      onPressed: orderable
                          ? () => _buy(context, ref, latest, shop)
                          : null,
                      icon: const Icon(Icons.shopping_bag_outlined),
                      label: Text(
                        orderable
                            ? context.tr('Buy now', 'ယခုဝယ်မည်')
                            : context.tr(
                                'Currently unavailable',
                                'ယခုမရနိုင်ပါ',
                              ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ─── Shop detail sheet ───────────────────────────────────

class _ShopDetailSheet extends ConsumerWidget {
  const _ShopDetailSheet({required this.shop});
  final Shop shop;

  Future<void> _buy(
    BuildContext context,
    WidgetRef ref,
    Product product,
    Shop shop,
  ) async {
    final placed = await showProductBuySheet(
      context,
      product: product,
      shop: shop,
    );
    if (placed != true) return;
    ref.invalidate(shopCatalogProvider);
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            context.tr('Order placed successfully', 'အော်ဒါ တင်ပြီးပါပြီ'),
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.appColors;
    final catalog = ref.watch(shopCatalogProvider).value;
    final latest =
        catalog?.shops.where((s) => s.id == shop.id).firstOrNull ?? shop;
    final products = catalog?.productsForShop(shop.id) ?? const <Product>[];
    final sorted = [...products]
      ..sort((a, b) {
        final stock = (b.isOrderable ? 1 : 0).compareTo(a.isOrderable ? 1 : 0);
        return stock != 0 ? stock : a.name.compareTo(b.name);
      });
    final address = latest.displayAddress.isNotEmpty
        ? latest.displayAddress
        : (latest.address ?? '').trim();
    final phone = (latest.phone ?? '').trim();

    return Container(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * 0.9,
      ),
      decoration: BoxDecoration(
        color: colors.bgSurface,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(26)),
        border: Border.all(color: colors.borderSubtle),
      ),
      child: SafeArea(
        top: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 14, 8, 10),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(14),
                    child: SizedBox.square(
                      dimension: 62,
                      child: AppwriteFileImage(
                        fileId: latest.logoFileId,
                        remoteUrl: latest.photoUrl,
                        placeholderIcon: Icons.storefront_outlined,
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          latest.name,
                          style: Theme.of(context).textTheme.titleLarge,
                        ),
                        if (address.isNotEmpty) ...[
                          const SizedBox(height: 4),
                          Text(
                            address,
                            style: Theme.of(context).textTheme.bodySmall
                                ?.copyWith(color: colors.textMuted),
                          ),
                        ],
                        if ((latest.ownerName ?? '').trim().isNotEmpty) ...[
                          const SizedBox(height: 2),
                          Text(
                            latest.ownerName!.trim(),
                            style: Theme.of(context).textTheme.bodySmall
                                ?.copyWith(color: colors.textMuted),
                          ),
                        ],
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: context.tr('Close', 'ပိတ်မည်'),
                    icon: const Icon(Icons.close),
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
            ),
            if (phone.isNotEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 0, 18, 12),
                child: Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () async {
                          await Clipboard.setData(ClipboardData(text: phone));
                          if (context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text(
                                  context.tr(
                                    'Phone number copied',
                                    'ဖုန်းနံပါတ် ကူးယူပြီးပါပြီ',
                                  ),
                                ),
                              ),
                            );
                          }
                        },
                        icon: const Icon(Icons.phone_outlined, size: 18),
                        label: Text(phone),
                      ),
                    ),
                  ],
                ),
              ),
            const Divider(height: 1),
            Expanded(
              child: sorted.isEmpty
                  ? Center(
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: Text(
                          context.tr(
                            'No products listed yet.',
                            'ပစ္စည်းများ မတင်ရသေးပါ။',
                          ),
                          style: Theme.of(context).textTheme.bodyMedium
                              ?.copyWith(color: colors.textMuted),
                        ),
                      ),
                    )
                  : ListView.separated(
                      padding: const EdgeInsets.fromLTRB(18, 14, 18, 24),
                      itemCount: sorted.length,
                      separatorBuilder: (_, _) => const Divider(height: 22),
                      itemBuilder: (context, index) {
                        final product = sorted[index];
                        final unit = product.unit?.trim() ?? '';
                        final orderable = product.isOrderable;
                        return Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            ClipRRect(
                              borderRadius: BorderRadius.circular(12),
                              child: SizedBox.square(
                                dimension: 68,
                                child: AppwriteFileImage(
                                  fileId: product.imageFileId,
                                  remoteUrl: product.photoUrl,
                                  placeholderIcon: Icons.inventory_2_outlined,
                                ),
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    product.name,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: Theme.of(context)
                                        .textTheme
                                        .titleSmall,
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    [
                                      formatMmk(product.price ?? 0),
                                      if (product.stock != null)
                                        unit.isEmpty
                                            ? '${product.stock} left'
                                            : '${product.stock} $unit left',
                                    ].join(' • '),
                                    style: Theme.of(context).textTheme.bodySmall
                                        ?.copyWith(
                                          color: orderable
                                              ? colors.accentInfo
                                              : colors.textMuted,
                                          fontWeight: FontWeight.w600,
                                        ),
                                  ),
                                  const SizedBox(height: 8),
                                  SizedBox(
                                    height: 46,
                                    child: FilledButton.icon(
                                      key: Key('shop_buy_${product.id}'),
                                      onPressed: orderable
                                          ? () => _buy(
                                              context,
                                              ref,
                                              product,
                                              latest,
                                            )
                                          : null,
                                      style: FilledButton.styleFrom(
                                        minimumSize: const Size(0, 46),
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 14,
                                        ),
                                        shape: RoundedRectangleBorder(
                                          borderRadius: BorderRadius.circular(
                                            14,
                                          ),
                                        ),
                                      ),
                                      icon: const Icon(
                                        Icons.shopping_bag_outlined,
                                        size: 18,
                                      ),
                                      label: Text(
                                        orderable
                                            ? context.tr('Buy now', 'ယခုဝယ်မည်')
                                            : context.tr(
                                                'Out of stock',
                                                'လက်ကျန်မရှိ',
                                              ),
                                        style: const TextStyle(fontSize: 14),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

// ─── Filters bottom sheet ───────────────────────────────

class _FilterSelection {
  const _FilterSelection({
    this.category,
    this.area,
    this.inStockOnly = false,
    required this.sort,
  });

  final String? category;
  final String? area;
  final bool inStockOnly;
  final _ProductSort sort;
}

class _FiltersSheet extends StatefulWidget {
  const _FiltersSheet({
    required this.mode,
    required this.catalog,
    required this.category,
    required this.area,
    required this.inStockOnly,
    required this.sort,
  });

  final _CatalogMode mode;
  final ShopCatalog catalog;
  final String? category;
  final String? area;
  final bool inStockOnly;
  final _ProductSort sort;

  @override
  State<_FiltersSheet> createState() => _FiltersSheetState();
}

class _FiltersSheetState extends State<_FiltersSheet> {
  String? _category;
  String? _area;
  bool _inStockOnly = false;
  _ProductSort _sort = _ProductSort.recommended;

  @override
  void initState() {
    super.initState();
    _category = widget.category;
    _area = widget.area;
    _inStockOnly = widget.inStockOnly;
    _sort = widget.sort;
  }

  Widget _sectionTitle(BuildContext context, String text) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Text(
        text,
        style: Theme.of(context).textTheme.labelLarge
            ?.copyWith(color: context.appColors.textMuted),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final isProducts = widget.mode == _CatalogMode.products;
    final categories = widget.catalog.categories;
    final areas = widget.catalog.areas;

    return Container(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * 0.82,
      ),
      decoration: BoxDecoration(
        color: colors.bgSurface,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
        border: Border.all(color: colors.borderSubtle),
      ),
      child: SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(18, 12, 18, 18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      context.tr(
                        'Filters & sorting',
                        'စစ်ထုတ်ခြင်းနှင့် စီစဉ်ခြင်း',
                      ),
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                  ),
                  IconButton(
                    tooltip: context.tr('Close', 'ပိတ်မည်'),
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              if (isProducts) ...[
                _sectionTitle(
                  context,
                  context.tr('Availability', 'လက်ကျန်အခြေအနေ'),
                ),
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: [
                    FilterChip(
                      key: const Key('filter_in_stock_chip'),
                      label: Text(
                        context.tr(
                          'In stock only',
                          'လက်ကျန်ရှိသော ပစ္စည်းများ',
                        ),
                      ),
                      selected: _inStockOnly,
                      onSelected: (v) => setState(() => _inStockOnly = v),
                      showCheckmark: false,
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                _sectionTitle(context, context.tr('Category', 'အမျိုးအစား')),
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: [
                    ChoiceChip(
                      label: Text(context.tr('All', 'အားလုံး')),
                      selected: _category == null,
                      onSelected: (_) => setState(() => _category = null),
                    ),
                    for (final category in categories)
                      ChoiceChip(
                        label: Text(category),
                        selected: _category == category,
                        onSelected: (_) => setState(() => _category = category),
                      ),
                  ],
                ),
                const SizedBox(height: 16),
                _sectionTitle(context, context.tr('Sort by', 'စီစဉ်ရန်')),
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: [
                    ChoiceChip(
                      label: Text(context.tr('Recommended', 'အကြံပြုအစီအစဉ်')),
                      selected: _sort == _ProductSort.recommended,
                      onSelected: (_) =>
                          setState(() => _sort = _ProductSort.recommended),
                    ),
                    ChoiceChip(
                      label: Text(
                        context.tr(
                          'Price: low to high',
                          'ဈေးနှုန်း: နည်းမှများ',
                        ),
                      ),
                      selected: _sort == _ProductSort.priceLow,
                      onSelected: (_) =>
                          setState(() => _sort = _ProductSort.priceLow),
                    ),
                    ChoiceChip(
                      label: Text(
                        context.tr(
                          'Price: high to low',
                          'ဈေးနှုန်း: များမှနည်း',
                        ),
                      ),
                      selected: _sort == _ProductSort.priceHigh,
                      onSelected: (_) =>
                          setState(() => _sort = _ProductSort.priceHigh),
                    ),
                  ],
                ),
              ] else ...[
                _sectionTitle(
                  context,
                  context.tr('Town or city', 'မြို့ သို့မဟုတ် ဒေသ'),
                ),
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: [
                    ChoiceChip(
                      label: Text(context.tr('All areas', 'ဒေသအားလုံး')),
                      selected: _area == null,
                      onSelected: (_) => setState(() => _area = null),
                    ),
                    for (final area in areas)
                      ChoiceChip(
                        label: Text(area),
                        selected: _area == area,
                        onSelected: (_) => setState(() => _area = area),
                      ),
                  ],
                ),
              ],
              const SizedBox(height: 20),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      key: const Key('reset_filters_button'),
                      onPressed: () => setState(() {
                        _category = null;
                        _area = null;
                        _inStockOnly = false;
                        _sort = _ProductSort.recommended;
                      }),
                      child: Text(context.tr('Reset', 'ပြန်လည်သတ်မှတ်')),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: FilledButton(
                      key: const Key('apply_filters_button'),
                      onPressed: () {
                        final category =
                            _category != null && categories.contains(_category)
                            ? _category
                            : null;
                        final area = _area != null && areas.contains(_area)
                            ? _area
                            : null;
                        Navigator.of(context).pop(
                          _FilterSelection(
                            category: category,
                            area: area,
                            inStockOnly: _inStockOnly,
                            sort: _sort,
                          ),
                        );
                      },
                      child: Text(context.tr('Apply', 'အသုံးပြုမည်')),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

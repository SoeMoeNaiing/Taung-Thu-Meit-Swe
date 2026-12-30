import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/i18n/l10n_ext.dart';
import '../../core/services/disease/disease_data_service.dart';
import '../../core/services/location/location_provider.dart';
import '../../core/services/shops/shop_catalog.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/appwrite_file_image.dart';
import '../../core/widgets/farm_ui_kit.dart';
import '../../core/widgets/product_buy_sheet.dart';
import '../market/market_map_screen.dart';

enum _CatalogMode { products, shops }

enum _ProductSort { recommended, priceLow, priceHigh }

typedef ShopMapBuilder = Widget Function(
  BuildContext context,
  Shop shop,
  double latitude,
  double longitude,
  double? originLatitude,
  double? originLongitude,
);

bool _hasMapCoordinates(Shop shop) {
  final lat = shop.lat;
  final lng = shop.lng;
  if (lat == null || lng == null) return false;
  if (!lat.isFinite || !lng.isFinite) return false;
  return lat.abs() <= 90 && lng.abs() <= 180;
}

class ShopsTab extends ConsumerStatefulWidget {
  const ShopsTab({
    super.key,
    this.topInset = 0,
    this.bottomInset = 0,
    this.mapBuilder,
  });

  final double topInset;
  final double bottomInset;

  /// Optional override for the shop map route (tests inject an offline tile
  /// provider). Defaults to the in-app [MarketMapScreen].
  final ShopMapBuilder? mapBuilder;

  @override
  ConsumerState<ShopsTab> createState() => _ShopsTabState();
}

class _CatalogIndex {
  _CatalogIndex(this.catalog)
    : shopById = {for (final s in catalog.shops) s.id: s},
      productsForShop = _groupProducts(catalog.products),
      categories = catalog.categories,
      areas = catalog.areas;

  final ShopCatalog catalog;
  final Map<String, Shop> shopById;
  final Map<String, List<Product>> productsForShop;
  final List<String> categories;
  final List<String> areas;

  static Map<String, List<Product>> _groupProducts(List<Product> products) {
    final grouped = <String, List<Product>>{};
    for (final product in products) {
      final shopId = product.shopId;
      if (shopId == null) continue;
      (grouped[shopId] ??= <Product>[]).add(product);
    }
    return grouped;
  }

  List<Product> productsFor(String shopId) =>
      productsForShop[shopId] ?? const <Product>[];
}

class _CatalogFilterKey {
  const _CatalogFilterKey({
    required this.catalog,
    required this.mode,
    required this.query,
    required this.category,
    required this.area,
    required this.inStockOnly,
    required this.sort,
  });

  final ShopCatalog catalog;
  final _CatalogMode mode;
  final String query;
  final String? category;
  final String? area;
  final bool inStockOnly;
  final _ProductSort sort;

  @override
  bool operator ==(Object other) {
    return other is _CatalogFilterKey &&
        identical(catalog, other.catalog) &&
        mode == other.mode &&
        query == other.query &&
        category == other.category &&
        area == other.area &&
        inStockOnly == other.inStockOnly &&
        sort == other.sort;
  }

  @override
  int get hashCode => Object.hash(
    identityHashCode(catalog),
    mode,
    query,
    category,
    area,
    inStockOnly,
    sort,
  );
}

class _ShopsAppBarDelegate extends SliverPersistentHeaderDelegate {
  _ShopsAppBarDelegate({
    required this.topInset,
    required this.hasChips,
    required this.bar,
  });

  final double topInset;
  final bool hasChips;
  final Widget bar;

  static const double horizontalInset = 12;
  static const double verticalPadding = 6;
  static const double rowHeight = 44;
  static const double chipGap = 4;
  static const double chipHeight = 44;
  static const double refreshHeight = 2;
  // FarmGlassSurface draws a 1px border and 1px Material shape edge.
  static const double _surfaceBorder = 2;

  static double barHeightFor({required bool hasChips}) =>
      verticalPadding * 2 +
      _surfaceBorder +
      rowHeight +
      (hasChips ? chipGap + chipHeight : 0);

  double get _barHeight => barHeightFor(hasChips: hasChips);

  double get _extent => topInset + _barHeight;

  @override
  double get minExtent => _extent;

  @override
  double get maxExtent => _extent;

  @override
  Widget build(
    BuildContext context,
    double shrinkOffset,
    bool overlapsContent,
  ) {
    // The whole header stays transparent so the ambient canvas reaches the top
    // edge and scrolling content can pass beneath the floating glass capsule.
    return Padding(
      padding: EdgeInsets.fromLTRB(
        horizontalInset,
        topInset,
        horizontalInset,
        0,
      ),
      child: SizedBox(height: _barHeight, child: bar),
    );
  }

  @override
  bool shouldRebuild(covariant _ShopsAppBarDelegate oldDelegate) {
    return true;
  }
}

class _ShopsTabState extends ConsumerState<ShopsTab> {
  final _searchController = TextEditingController();
  bool _searchOpen = false;
  _CatalogMode _mode = _CatalogMode.products;
  _ProductSort _sort = _ProductSort.recommended;
  String? _category;
  String? _area;
  bool _inStockOnly = false;
  ShopCatalog? _catalogIndexCatalog;
  _CatalogIndex? _catalogIndexSource;
  _CatalogFilterKey? _filterKey;
  List<Product> _filteredProducts = const [];
  List<Shop> _filteredShops = const [];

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
      builder: (_) => _ShopDetailSheet(shop: shop, onShowMap: _openShopMap),
    );
  }

  Future<void> _openShopMap(Shop shop) async {
    final lat = shop.lat;
    final lng = shop.lng;
    if (lat == null || lng == null || !_hasMapCoordinates(shop)) return;
    final farm = ref.read(farmLocationControllerProvider).location;
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (routeContext) =>
            widget.mapBuilder?.call(
              routeContext,
              shop,
              lat,
              lng,
              farm.lat,
              farm.lng,
            ) ??
            MarketMapScreen(
              latitude: lat,
              longitude: lng,
              title: shop.name,
              originLatitude: farm.lat,
              originLongitude: farm.lng,
            ),
      ),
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
    final colors = context.appColors;
    return InputChip(
      label: Text(label),
      onDeleted: onDeleted,
      deleteIcon: const Icon(Icons.close, size: 16),
      deleteIconColor: colors.brandStrong,
      visualDensity: VisualDensity.standard,
      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
      labelStyle: Theme.of(context).textTheme.labelSmall
          ?.copyWith(color: colors.brandStrong, fontWeight: FontWeight.w600),
      backgroundColor: colors.brandTint,
      selectedColor: colors.brandTint,
      side: BorderSide(color: colors.brandStrong.withValues(alpha: 0.18)),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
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
      _searchOpen = false;
      _searchController.clear();
      _category = null;
      _area = null;
      _inStockOnly = false;
      _sort = _ProductSort.recommended;
    });
  }

  void _openSearch() {
    setState(() => _searchOpen = true);
  }

  void _closeSearch() {
    FocusScope.of(context).unfocus();
    setState(() {
      _searchController.clear();
      _searchOpen = false;
    });
  }

  Widget _buildModeToggle(BuildContext context, {required bool isDark}) {
    final colors = context.appColors;
    return Material(
      color: colors.bgSurface.withValues(alpha: isDark ? 0.36 : 0.72),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: colors.borderSubtle),
      ),
      clipBehavior: Clip.antiAlias,
      child: Row(
        children: [
          Expanded(
            child: _ModeButton(
              buttonKey: const Key('shops_mode_products'),
              label: context.tr('Supplies', 'ပစ္စည်းများ'),
              selected: _mode == _CatalogMode.products,
              onTap: () => _setMode(_CatalogMode.products),
            ),
          ),
          Expanded(
            child: _ModeButton(
              buttonKey: const Key('shops_mode_shops'),
              label: context.tr('Shops', 'ဆိုင်များ'),
              selected: _mode == _CatalogMode.shops,
              onTap: () => _setMode(_CatalogMode.shops),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCommandRow(
    BuildContext context,
    AppColors colors,
    ShopCatalog? catalog, {
    required bool isDark,
  }) {
    return Row(
      children: [
        Expanded(
          child: Align(
            alignment: Alignment.centerLeft,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 196),
              child: SizedBox(
                height: _ShopsAppBarDelegate.rowHeight,
                child: _buildModeToggle(context, isDark: isDark),
              ),
            ),
          ),
        ),
        _buildIconAction(
          context,
          key: const Key('shops_search_button'),
          tooltip: context.tr('Search', 'ရှာဖွေရန်'),
          icon: Icons.search_rounded,
          onPressed: _openSearch,
        ),
        _buildFilterAction(context, colors, catalog),
        _buildIconAction(
          context,
          key: const Key('open_orders_button'),
          tooltip: context.tr('My orders', 'အော်ဒါများ'),
          icon: Icons.receipt_long_outlined,
          onPressed: () => context.push('/orders'),
        ),
      ],
    );
  }

  Widget _buildSearchRow(
    BuildContext context,
    AppColors colors,
    ShopCatalog? catalog, {
    required bool isDark,
  }) {
    return Row(
      children: [
        Expanded(child: _buildSearchField(context, colors, isDark: isDark)),
        _buildFilterAction(context, colors, catalog),
        _buildIconAction(
          context,
          key: const Key('shops_search_close_button'),
          tooltip: context.tr('Close search', 'ရှာဖွေမှု ပိတ်ရန်'),
          icon: Icons.close_rounded,
          onPressed: _closeSearch,
        ),
      ],
    );
  }

  Widget _buildSearchField(
    BuildContext context,
    AppColors colors, {
    required bool isDark,
  }) {
    final theme = Theme.of(context);
    final fieldFill = colors.bgSurface.withValues(alpha: isDark ? 0.62 : 0.9);
    return TextField(
      key: const Key('shops_search_field'),
      controller: _searchController,
      autofocus: true,
      onChanged: (_) => setState(() {}),
      textInputAction: TextInputAction.search,
      style: theme.textTheme.bodyMedium?.copyWith(fontSize: 14),
      decoration: InputDecoration(
        hintText: _mode == _CatalogMode.products
            ? context.tr(
                'Search supplies or shops',
                'ပစ္စည်း သို့မဟုတ် ဆိုင် ရှာရန်',
              )
            : context.tr(
                'Search shops or towns',
                'ဆိုင် သို့မဟုတ် မြို့ ရှာရန်',
              ),
        hintStyle: theme.textTheme.bodyMedium?.copyWith(
          color: colors.textMuted,
          fontSize: 13.5,
        ),
        isDense: true,
        filled: true,
        fillColor: fieldFill,
        contentPadding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
        prefixIcon: Icon(Icons.search, color: colors.brandStrong, size: 20),
        prefixIconConstraints: const BoxConstraints(
          minWidth: 36,
          minHeight: _ShopsAppBarDelegate.rowHeight,
        ),
        suffixIcon: _searchController.text.isEmpty
            ? null
            : IconButton(
                tooltip: context.tr('Clear search', 'ရှာဖွေမှု ရှင်းရန်'),
                icon: const Icon(Icons.close, size: 18),
                constraints: const BoxConstraints.tightFor(
                  width: 40,
                  height: 40,
                ),
                padding: EdgeInsets.zero,
                onPressed: () {
                  setState(_searchController.clear);
                },
              ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: colors.borderSubtle),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: colors.borderSubtle),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: colors.brandStrong, width: 1.6),
        ),
      ),
    );
  }

  Widget _buildFilterAction(
    BuildContext context,
    AppColors colors,
    ShopCatalog? catalog,
  ) {
    return _buildIconAction(
      context,
      key: const Key('shops_filters_button'),
      tooltip: context.tr('Filter & sort', 'စစ်ထုတ်ရန်'),
      icon: Icons.tune_rounded,
      onPressed: catalog == null ? null : () => _openFilters(catalog),
      active: _hasActiveFilters,
      badge: _hasActiveFilters && _activeFilterCount > 0
          ? Container(
              key: const Key('shops_filter_badge'),
              constraints: const BoxConstraints(minWidth: 18, minHeight: 18),
              padding: const EdgeInsets.symmetric(horizontal: 4),
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: colors.brandPrimary,
                borderRadius: BorderRadius.circular(9),
                border: Border.all(color: colors.bgSurface, width: 1.5),
              ),
              child: Text(
                '$_activeFilterCount',
                style: TextStyle(
                  color: colors.onBrand,
                  fontSize: 10,
                  fontWeight: FontWeight.w700,
                  height: 1,
                ),
              ),
            )
          : null,
    );
  }

  Widget _buildIconAction(
    BuildContext context, {
    required Key key,
    required String tooltip,
    required IconData icon,
    required VoidCallback? onPressed,
    bool active = false,
    Widget? badge,
  }) {
    final colors = context.appColors;
    final button = IconButton(
      key: key,
      onPressed: onPressed,
      tooltip: tooltip,
      icon: Icon(icon, size: 22),
      padding: EdgeInsets.zero,
      constraints: const BoxConstraints.tightFor(
        width: _ShopsAppBarDelegate.rowHeight,
        height: _ShopsAppBarDelegate.rowHeight,
      ),
      style: IconButton.styleFrom(
        foregroundColor: colors.brandStrong,
        backgroundColor: active ? colors.brandTint : Colors.transparent,
        disabledForegroundColor: colors.textMuted.withValues(alpha: 0.45),
        minimumSize: const Size(
          _ShopsAppBarDelegate.rowHeight,
          _ShopsAppBarDelegate.rowHeight,
        ),
        maximumSize: const Size(
          _ShopsAppBarDelegate.rowHeight,
          _ShopsAppBarDelegate.rowHeight,
        ),
        padding: EdgeInsets.zero,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
    );
    if (badge == null) return button;
    return Stack(
      clipBehavior: Clip.none,
      children: [
        button,
        Positioned(top: 2, right: 2, child: IgnorePointer(child: badge)),
      ],
    );
  }

  Widget _buildActiveFiltersRow(BuildContext context, List<Widget> chips) {
    final colors = context.appColors;
    return Row(
      children: [
        Expanded(
          child: SingleChildScrollView(
            key: const Key('shops_active_filters_strip'),
            scrollDirection: Axis.horizontal,
            physics: const ClampingScrollPhysics(),
            child: Row(
              children: [
                for (var i = 0; i < chips.length; i++) ...[
                  if (i > 0) const SizedBox(width: 6),
                  Center(child: chips[i]),
                ],
              ],
            ),
          ),
        ),
        const SizedBox(width: 2),
        TextButton(
          key: const Key('clear_filters_button'),
          onPressed: _clearFilters,
          style: TextButton.styleFrom(
            foregroundColor: colors.brandStrong,
            minimumSize: const Size(0, _ShopsAppBarDelegate.rowHeight),
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            padding: const EdgeInsets.symmetric(horizontal: 10),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
          ),
          child: Text(
            context.tr('Clear', 'ရှင်းမည်'),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
          ),
        ),
      ],
    );
  }

  Widget _buildAppBar(
    BuildContext context,
    AppColors colors,
    ShopCatalog? catalog, {
    required bool isRefreshing,
  }) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final chips = _activeFilterChips(context);

    return FarmGlassSurface(
      key: const Key('shops_app_bar'),
      radius: 24,
      blur: 14,
      padding: EdgeInsets.zero,
      child: Stack(
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: 4,
              vertical: _ShopsAppBarDelegate.verticalPadding,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SizedBox(
                  height: _ShopsAppBarDelegate.rowHeight,
                  child: _searchOpen
                      ? _buildSearchRow(
                          context,
                          colors,
                          catalog,
                          isDark: isDark,
                        )
                      : _buildCommandRow(
                          context,
                          colors,
                          catalog,
                          isDark: isDark,
                        ),
                ),
                if (chips.isNotEmpty) ...[
                  const SizedBox(height: _ShopsAppBarDelegate.chipGap),
                  SizedBox(
                    height: _ShopsAppBarDelegate.chipHeight,
                    child: _buildActiveFiltersRow(context, chips),
                  ),
                ],
              ],
            ),
          ),
          if (isRefreshing)
            Positioned(
              left: 16,
              right: 16,
              bottom: 0,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(2),
                child: LinearProgressIndicator(
                  minHeight: _ShopsAppBarDelegate.refreshHeight,
                  color: colors.brandStrong,
                  backgroundColor: colors.leafMint200,
                ),
              ),
            ),
        ],
      ),
    );
  }

  _CatalogIndex _indexFor(ShopCatalog catalog) {
    if (identical(_catalogIndexCatalog, catalog) &&
        _catalogIndexSource != null) {
      return _catalogIndexSource!;
    }
    final index = _CatalogIndex(catalog);
    _catalogIndexCatalog = catalog;
    _catalogIndexSource = index;
    return index;
  }

  void _ensureFiltered(ShopCatalog catalog, _CatalogIndex index) {
    final query = _searchController.text.trim().toLowerCase();
    final category = _category != null && index.categories.contains(_category)
        ? _category
        : null;
    final area = _area != null && index.areas.contains(_area) ? _area : null;
    final key = _CatalogFilterKey(
      catalog: catalog,
      mode: _mode,
      query: query,
      category: category,
      area: area,
      inStockOnly: _inStockOnly,
      sort: _sort,
    );
    if (key == _filterKey) return;
    _filterKey = key;
    _filteredProducts = _computeProducts(
      index,
      query: query,
      category: category,
    );
    _filteredShops = _computeShops(index, query: query, area: area);
  }

  List<Product> _computeProducts(
    _CatalogIndex index, {
    required String query,
    required String? category,
  }) {
    final items = index.catalog.products.where((p) {
      if (_inStockOnly && !p.isOrderable) return false;
      if (category != null && (p.category ?? '').trim() != category) {
        return false;
      }
      if (query.isNotEmpty) {
        final shopName = index.shopById[p.shopId]?.name ?? '';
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

  List<Shop> _computeShops(
    _CatalogIndex index, {
    required String query,
    required String? area,
  }) {
    final items = index.catalog.shops.where((s) {
      if (area != null) {
        final places = [s.township, s.city].whereType<String>();
        if (!places.any((p) => p.trim() == area)) return false;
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
      final ac = index.productsFor(a.id).length;
      final bc = index.productsFor(b.id).length;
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
    final index = catalog == null ? null : _indexFor(catalog);
    if (catalog != null && index != null) {
      _ensureFiltered(catalog, index);
    }

    final hasActiveChips =
        _hasActiveFilters && _activeFilterChips(context).isNotEmpty;
    final countLabel = index == null
        ? null
        : _mode == _CatalogMode.products
        ? context.tr(
            '${_filteredProducts.length} item${_filteredProducts.length == 1 ? '' : 's'}',
            'ပစ္စည်း ${_filteredProducts.length} မျိုး',
          )
        : context.tr(
            '${_filteredShops.length} shop${_filteredShops.length == 1 ? '' : 's'}',
            'ဆိုင် ${_filteredShops.length} ဆိုင်',
          );

    return RefreshIndicator(
      onRefresh: _refresh,
      edgeOffset:
          widget.topInset +
          _ShopsAppBarDelegate.barHeightFor(hasChips: hasActiveChips) +
          8,
      child: CustomScrollView(
        key: const Key('shops_scroll_view'),
        physics: const AlwaysScrollableScrollPhysics(),
        scrollCacheExtent: const ScrollCacheExtent.pixels(600),
        slivers: [
          SliverPersistentHeader(
            pinned: true,
            delegate: _ShopsAppBarDelegate(
              topInset: widget.topInset,
              hasChips: hasActiveChips,
              bar: _buildAppBar(
                context,
                colors,
                catalog,
                isRefreshing: isRefreshing,
              ),
            ),
          ),
          _buildCatalogHeader(context, colors, countLabel),
          ..._buildBody(context, colors, catalogAsync, index),
        ],
      ),
    );
  }

  Widget _buildCatalogHeader(
    BuildContext context,
    AppColors colors,
    String? countLabel,
  ) {
    final theme = Theme.of(context);
    return SliverPadding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
      sliver: SliverToBoxAdapter(
        child: Row(
          key: const Key('shops_catalog_header'),
          crossAxisAlignment: CrossAxisAlignment.baseline,
          textBaseline: TextBaseline.alphabetic,
          children: [
            Expanded(
              child: Text(
                context.tr('Farm shop', 'လယ်ယာဆိုင်'),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.titleLarge?.copyWith(
                  color: colors.textMain,
                  fontSize: 20,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            if (countLabel != null) ...[
              const SizedBox(width: 8),
              Text(
                countLabel,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: colors.textMuted,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  List<Widget> _buildBody(
    BuildContext context,
    AppColors colors,
    AsyncValue<ShopCatalog> catalogAsync,
    _CatalogIndex? index,
  ) {
    final catalog = catalogAsync.value;
    if (catalog == null || index == null) {
      if (catalogAsync.hasError) {
        return [
          SliverFillRemaining(
            hasScrollBody: false,
            child: Padding(
              padding: EdgeInsets.fromLTRB(16, 12, 16, 24 + widget.bottomInset),
              child: Center(
                child: FarmCard(
                  child: FarmEmptyState(
                    icon: Icons.cloud_off_outlined,
                    title: context.tr(
                      'Could not load the farm shop.',
                      'လယ်ယာဆိုင်ကို မရယူနိုင်ပါ။',
                    ),
                    subtitle: context.tr(
                      'Check your connection and try again.',
                      'အင်တာနက် စစ်ဆေးပြီး ထပ်ကြိုးစားပါ။',
                    ),
                    actionLabel: context.tr('Try again', 'ထပ်စမ်းပါ'),
                    onAction: () => ref.invalidate(shopCatalogProvider),
                  ),
                ),
              ),
            ),
          ),
        ];
      }
      return [
        SliverFillRemaining(
          hasScrollBody: false,
          child: Padding(
            padding: EdgeInsets.only(bottom: widget.bottomInset),
            child: const Center(child: CircularProgressIndicator()),
          ),
        ),
      ];
    }

    if (_mode == _CatalogMode.products) {
      return _buildProducts(context, colors, index);
    }
    return _buildShops(context, colors, index);
  }

  List<Widget> _buildProducts(
    BuildContext context,
    AppColors colors,
    _CatalogIndex catalogIndex,
  ) {
    final items = _filteredProducts;
    return [
      if (items.isEmpty)
        SliverFillRemaining(
          hasScrollBody: false,
          child: Padding(
            padding: EdgeInsets.only(bottom: widget.bottomInset),
            child: _EmptyState(
              icon: Icons.search_off_rounded,
              title: context.tr(
                'No matching supplies',
                'ကိုက်ညီသော ပစ္စည်းမရှိပါ',
              ),
              subtitle: context.tr(
                'Try a different search or clear the filters.',
                'အခြားရှာဖွေမှုဖြင့် စမ်းပါ သို့မဟုတ် စစ်ထုတ်မှုများ ရှင်းပါ။',
              ),
              actionLabel: context.tr('Clear filters', 'စစ်ထုတ်မှု ရှင်းမည်'),
              onAction: _clearFilters,
            ),
          ),
        )
      else
        SliverLayoutBuilder(
          builder: (context, constraints) {
            final width = constraints.crossAxisExtent;
            if (width < 720) {
              return SliverPadding(
                padding: EdgeInsets.fromLTRB(
                  16,
                  2,
                  16,
                  28 + widget.bottomInset,
                ),
                sliver: SliverList.separated(
                  itemCount: items.length,
                  addAutomaticKeepAlives: false,
                  separatorBuilder: (_, _) => const SizedBox(height: 12),
                  itemBuilder: (context, index) {
                    final product = items[index];
                    final shop = product.shopId == null
                        ? null
                        : catalogIndex.shopById[product.shopId];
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
              padding: EdgeInsets.fromLTRB(16, 2, 16, 28 + widget.bottomInset),
              sliver: SliverGrid(
                gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: columns,
                  crossAxisSpacing: 12,
                  mainAxisSpacing: 12,
                  mainAxisExtent: 244,
                ),
                delegate: SliverChildBuilderDelegate(
                  (context, index) {
                    final product = items[index];
                    final shop = product.shopId == null
                        ? null
                        : catalogIndex.shopById[product.shopId];
                    return _ProductGridCard(
                      product: product,
                      shop: shop,
                      onTap: () => _openProduct(product),
                      onBuy: product.isOrderable ? () => _buy(product) : null,
                    );
                  },
                  childCount: items.length,
                  addAutomaticKeepAlives: false,
                ),
              ),
            );
          },
        ),
    ];
  }

  List<Widget> _buildShops(
    BuildContext context,
    AppColors colors,
    _CatalogIndex index,
  ) {
    final shops = _filteredShops;
    return [
      if (shops.isEmpty)
        SliverFillRemaining(
          hasScrollBody: false,
          child: Padding(
            padding: EdgeInsets.only(bottom: widget.bottomInset),
            child: _EmptyState(
              icon: Icons.store_mall_directory_outlined,
              title: context.tr('No matching shops', 'ကိုက်ညီသော ဆိုင်မရှိပါ'),
              subtitle: context.tr(
                'Try another town or clear the filters.',
                'အခြားမြို့ ရွေးပါ သို့မဟုတ် စစ်ထုတ်မှုများ ရှင်းပါ။',
              ),
              actionLabel: context.tr('Clear filters', 'စစ်ထုတ်မှု ရှင်းမည်'),
              onAction: _clearFilters,
            ),
          ),
        )
      else
        SliverPadding(
          padding: EdgeInsets.fromLTRB(16, 2, 16, 28 + widget.bottomInset),
          sliver: SliverList.separated(
            itemCount: shops.length,
            addAutomaticKeepAlives: false,
            separatorBuilder: (_, _) => const SizedBox(height: 12),
            itemBuilder: (context, itemIndex) {
              final shop = shops[itemIndex];
              final products = index.productsFor(shop.id);
              return _ShopCard(
                shop: shop,
                products: products,
                onTap: () => _openShop(shop),
                onMap: _hasMapCoordinates(shop)
                    ? () => _openShopMap(shop)
                    : null,
              );
            },
          ),
        ),
    ];
  }
}

// ─── Sheet handle ────────────────────────────────────────

class _SheetHandle extends StatelessWidget {
  const _SheetHandle();

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    return Container(
      width: 42,
      height: 4,
      decoration: BoxDecoration(
        color: colors.borderSubtle,
        borderRadius: BorderRadius.circular(2),
      ),
    );
  }
}

// ─── Mode toggle ─────────────────────────────────────────

class _ModeButton extends StatelessWidget {
  const _ModeButton({
    required this.buttonKey,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final Key buttonKey;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final foreground = selected ? colors.onBrand : colors.brandStrong;
    return Semantics(
      button: true,
      selected: selected,
      child: Material(
        key: buttonKey,
        color: selected ? colors.brandPrimary : Colors.transparent,
        child: InkWell(
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 44),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
              child: Center(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.labelLarge?.copyWith(
                    color: foreground,
                    fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
                    fontSize: 13,
                    height: 1.1,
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
    final available = product.isOrderable;
    final thumbPx = (68 * MediaQuery.devicePixelRatioOf(context)).round();
    final statusLabel = product.isOutOfStock
        ? context.tr('Out of stock', 'လက်ကျန်မရှိ')
        : context.tr('Unavailable', 'မရနိုင်ပါ');
    final stockLabel = stock != null && stock > 0
        ? (unit.isEmpty
              ? context.tr('$stock in stock', 'လက်ကျန် $stock')
              : context.tr('$stock $unit in stock', 'လက်ကျန် $stock $unit'))
        : context.tr(
            product.isOutOfStock ? 'Out of stock' : 'Available',
            product.isOutOfStock ? 'လက်ကျန်မရှိ' : 'ရနိုင်သည်',
          );
    final buyTooltip = available
        ? context.tr('Buy now', 'ယခုဝယ်မည်')
        : statusLabel;
    final stockPillStyle = Theme.of(context).textTheme.labelSmall?.copyWith(
      color: product.isOutOfStock ? colors.accentHarvest : colors.textMuted,
      fontSize: 11.5,
      fontWeight: FontWeight.w600,
      height: 1.2,
    );

    return FarmCard(
      key: Key('product_card_${product.id}'),
      color: colors.matteCardSurface,
      borderColor: colors.borderSubtle,
      padding: const EdgeInsets.all(10),
      radius: 16,
      blur: 0,
      glow: false,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Container(
              width: 68,
              height: 68,
              decoration: BoxDecoration(
                color: colors.leafSurfaceAlt,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: colors.borderSubtle),
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(13),
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    AppwriteFileImage(
                      fileId: product.imageFileId,
                      remoteUrl: product.photoUrl,
                      cacheWidth: thumbPx,
                      cacheHeight: thumbPx,
                      placeholderIcon: Icons.inventory_2_outlined,
                    ),
                    if (!available)
                      Container(
                        color: Colors.black.withValues(alpha: 0.45),
                        alignment: Alignment.center,
                        padding: const EdgeInsets.all(4),
                        child: Text(
                          statusLabel,
                          maxLines: 3,
                          overflow: TextOverflow.ellipsis,
                          textAlign: TextAlign.center,
                          style: Theme.of(context).textTheme.labelSmall
                              ?.copyWith(
                                color: Colors.white,
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                height: 1.15,
                              ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 72),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      product.name,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        color: colors.textMain,
                        fontSize: 15.5,
                        fontWeight: FontWeight.w700,
                        height: 1.22,
                      ),
                    ),
                    const SizedBox(height: 2),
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
                            shop?.name ??
                                context.tr('Shop unavailable', 'ဆိုင်မရှိပါ'),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: Theme.of(context).textTheme.bodySmall
                                ?.copyWith(
                                  color: colors.textMuted,
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w500,
                                  height: 1.2,
                                ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Wrap(
                      spacing: 6,
                      runSpacing: 2,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(
                          formatMmk(product.price ?? 0),
                          style: Theme.of(context).textTheme.titleMedium
                              ?.copyWith(
                                color: colors.accentHarvest,
                                fontSize: 18,
                                fontWeight: FontWeight.w700,
                                height: 1.1,
                              ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: product.isOutOfStock
                                ? colors.accentHarvestTint
                                : colors.leafMist50,
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(stockLabel, style: stockPillStyle),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 8),
            FarmIconActionButton(
              buttonKey: Key('buy_product_${product.id}'),
              icon: Icons.shopping_bag_outlined,
              tooltip: buyTooltip,
              onPressed: onBuy,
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
    final available = product.isOrderable;
    final imageHeightPx = (104 * MediaQuery.devicePixelRatioOf(context))
        .round();
    final statusLabel = product.isOutOfStock
        ? context.tr('Out of stock', 'လက်ကျန်မရှိ')
        : context.tr('Unavailable', 'မရနိုင်ပါ');
    final buyTooltip = available
        ? context.tr('Buy now', 'ယခုဝယ်မည်')
        : statusLabel;

    return FarmCard(
      key: Key('product_card_${product.id}'),
      color: colors.matteCardSurface,
      borderColor: colors.borderSubtle,
      padding: EdgeInsets.zero,
      radius: 16,
      blur: 0,
      glow: false,
      child: InkWell(
        onTap: onTap,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(
              height: 104,
              child: ColoredBox(
                color: colors.leafSurfaceAlt,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    AppwriteFileImage(
                      fileId: product.imageFileId,
                      remoteUrl: product.photoUrl,
                      cacheHeight: imageHeightPx,
                      placeholderIcon: Icons.inventory_2_outlined,
                    ),
                    if (!available)
                      Container(
                        color: Colors.black.withValues(alpha: 0.42),
                        alignment: Alignment.center,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: colors.bgSurface,
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            statusLabel,
                            style: Theme.of(context).textTheme.labelSmall
                                ?.copyWith(
                                  color: colors.textMain,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(10, 9, 10, 9),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            product.name,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: Theme.of(context).textTheme.titleSmall
                                ?.copyWith(
                                  color: colors.textMain,
                                  fontSize: 14.5,
                                  fontWeight: FontWeight.w700,
                                  height: 1.22,
                                ),
                          ),
                          const SizedBox(height: 2),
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
                                  shop?.name ??
                                      context.tr(
                                        'Shop unavailable',
                                        'ဆိုင်မရှိပါ',
                                      ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: Theme.of(context).textTheme.bodySmall
                                      ?.copyWith(
                                        color: colors.textMuted,
                                        fontSize: 12,
                                        fontWeight: FontWeight.w500,
                                        height: 1.2,
                                      ),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 4),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Expanded(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                formatMmk(product.price ?? 0),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: Theme.of(context).textTheme.titleSmall
                                    ?.copyWith(
                                      color: colors.accentHarvest,
                                      fontSize: 17,
                                      fontWeight: FontWeight.w700,
                                      height: 1.1,
                                    ),
                              ),
                              if (stock != null && stock > 0) ...[
                                const SizedBox(height: 2),
                                Text(
                                  unit.isEmpty ? '$stock' : '$stock $unit',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: Theme.of(context).textTheme.labelSmall
                                      ?.copyWith(
                                        color: colors.textMuted,
                                        fontSize: 11,
                                        fontWeight: FontWeight.w600,
                                        height: 1.2,
                                      ),
                                ),
                              ],
                            ],
                          ),
                        ),
                        const SizedBox(width: 6),
                        FarmIconActionButton(
                          buttonKey: Key('buy_product_${product.id}'),
                          icon: Icons.shopping_bag_outlined,
                          tooltip: buyTooltip,
                          onPressed: onBuy,
                        ),
                      ],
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
    this.onMap,
  });

  final Shop shop;
  final List<Product> products;
  final VoidCallback onTap;
  final VoidCallback? onMap;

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
    final phone = (shop.phone ?? '').trim();
    final inStockCount = products.where((p) => p.isOrderable).length;
    final listed = products.length;
    final logoPx = (62 * MediaQuery.devicePixelRatioOf(context)).round();

    return FarmCard(
      key: Key('shop_card_${shop.id}'),
      padding: const EdgeInsets.all(12),
      blur: 0,
      glow: false,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(14),
                child: SizedBox.square(
                  dimension: 62,
                  child: AppwriteFileImage(
                    fileId: shop.logoFileId,
                    remoteUrl: shop.photoUrl,
                    cacheWidth: logoPx,
                    cacheHeight: logoPx,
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
                      FarmInfoRow(
                        icon: Icons.location_on_outlined,
                        text: address,
                        iconSize: 14,
                        gap: 3,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        textStyle: Theme.of(context).textTheme.bodySmall
                            ?.copyWith(color: colors.textMuted),
                      ),
                    ],
                    const SizedBox(height: 5),
                    Text(
                      listed == 0
                          ? context.tr(
                              'No products listed yet',
                              'ပစ္စည်းများ မတင်ရသေးပါ',
                            )
                          : context.tr(
                              '$listed item${listed == 1 ? '' : 's'} · $inStockCount in stock',
                              'ပစ္စည်း $listed မျိုး · လက်ကျန်ရှိ $inStockCount',
                            ),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.labelSmall?.copyWith(
                        color: colors.brandStrong,
                        fontWeight: FontWeight.w600,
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
              color: colors.leafSurfaceAlt,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
                side: BorderSide(color: colors.borderSubtle),
              ),
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                onTap: () => _copyPhone(context),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 44),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 8,
                    ),
                    child: Row(
                      children: [
                        FarmIconBadge(
                          icon: Icons.phone_outlined,
                          size: 28,
                          iconSize: 16,
                          radius: 9,
                          background: colors.brandTint,
                          foreground: colors.brandStrong,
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
                                  fontWeight: FontWeight.w600,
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
            ),
          ],
          const SizedBox(height: 10),
          if (onMap != null) ...[
            FarmActionButton(
              buttonKey: Key('shop_map_${shop.id}'),
              label: context.tr('Map route', 'မြေပုံလမ်းကြောင်း'),
              icon: Icons.map_outlined,
              variant: FarmButtonVariant.outline,
              height: 44,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              labelStyle: const TextStyle(fontSize: 14),
              onPressed: onMap,
            ),
            const SizedBox(height: 8),
          ],
          FarmActionButton(
            buttonKey: Key('view_products_${shop.id}'),
            label: context.tr('View products', 'ပစ္စည်းများ ကြည့်မည်'),
            icon: Icons.storefront_outlined,
            height: 48,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            labelStyle: const TextStyle(fontSize: 14.5),
            onPressed: onTap,
          ),
        ],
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
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 24, 24, 32),
      child: Center(
        child: FarmEmptyState(
          icon: icon,
          title: title,
          subtitle: subtitle,
          actionLabel: actionLabel,
          onAction: onAction,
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
    final dpr = MediaQuery.devicePixelRatioOf(context);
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
      key: const Key('shops_product_detail_sheet'),
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * 0.9,
      ),
      decoration: BoxDecoration(
        color: colors.bgSurface,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
        border: Border.all(color: colors.borderSubtle),
      ),
      child: SafeArea(
        top: false,
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 10, 8, 6),
                child: Row(
                  children: [
                    const SizedBox(width: 36),
                    const Expanded(child: Center(child: _SheetHandle())),
                    IconButton(
                      tooltip: context.tr('Close', 'ပိတ်မည်'),
                      constraints: const BoxConstraints.tightFor(
                        width: 44,
                        height: 44,
                      ),
                      padding: EdgeInsets.zero,
                      icon: const Icon(Icons.close),
                      onPressed: () => Navigator.of(context).pop(),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 18),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(16),
                  child: AspectRatio(
                    aspectRatio: 16 / 10,
                    child: LayoutBuilder(
                      builder: (context, constraints) {
                        final cacheWidth =
                            constraints.hasBoundedWidth &&
                                constraints.maxWidth > 0
                            ? (constraints.maxWidth * dpr).round()
                            : null;
                        return AppwriteFileImage(
                          fileId: latest.imageFileId,
                          remoteUrl: latest.photoUrl,
                          cacheWidth: cacheWidth,
                          placeholderIcon: Icons.inventory_2_outlined,
                        );
                      },
                    ),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 14, 18, 20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if ((latest.category ?? '').trim().isNotEmpty) ...[
                      Align(
                        alignment: Alignment.centerLeft,
                        child: FarmPill(
                          label: latest.category!.trim(),
                          foreground: colors.brandStrong,
                          background: colors.brandTint,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 4,
                          ),
                        ),
                      ),
                      const SizedBox(height: 8),
                    ],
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
                      crossAxisAlignment: CrossAxisAlignment.start,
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
                                      color: colors.accentHarvest,
                                      fontWeight: FontWeight.w700,
                                    ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 12),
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
                                        ? colors.brandStrong
                                        : Theme.of(context).colorScheme.error,
                                    fontWeight: FontWeight.w600,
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
                          color: colors.leafSurfaceAlt,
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
                                  cacheWidth: (42 * dpr).round(),
                                  cacheHeight: (42 * dpr).round(),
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
                    FarmActionButton(
                      label: orderable
                          ? context.tr('Buy now', 'ယခုဝယ်မည်')
                          : context.tr('Currently unavailable', 'ယခုမရနိုင်ပါ'),
                      icon: Icons.shopping_bag_outlined,
                      height: 54,
                      onPressed: orderable
                          ? () => _buy(context, ref, latest, shop)
                          : null,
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
  const _ShopDetailSheet({required this.shop, this.onShowMap});
  final Shop shop;
  final ValueChanged<Shop>? onShowMap;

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
    final dpr = MediaQuery.devicePixelRatioOf(context);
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
      key: const Key('shops_shop_detail_sheet'),
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * 0.9,
      ),
      decoration: BoxDecoration(
        color: colors.bgSurface,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
        border: Border.all(color: colors.borderSubtle),
      ),
      child: SafeArea(
        top: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 10, 8, 6),
              child: Row(
                children: [
                  const SizedBox(width: 36),
                  const Expanded(child: Center(child: _SheetHandle())),
                  IconButton(
                    tooltip: context.tr('Close', 'ပိတ်မည်'),
                    constraints: const BoxConstraints.tightFor(
                      width: 44,
                      height: 44,
                    ),
                    padding: EdgeInsets.zero,
                    icon: const Icon(Icons.close),
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 2, 18, 12),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(14),
                    child: SizedBox.square(
                      dimension: 60,
                      child: AppwriteFileImage(
                        fileId: latest.logoFileId,
                        remoteUrl: latest.photoUrl,
                        cacheWidth: (60 * dpr).round(),
                        cacheHeight: (60 * dpr).round(),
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
                ],
              ),
            ),
            if (phone.isNotEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 0, 18, 12),
                child: OutlinedButton(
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
                  style: OutlinedButton.styleFrom(
                    foregroundColor: colors.brandStrong,
                    minimumSize: const Size(0, 48),
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    side: BorderSide(color: colors.borderSubtle),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const Icon(Icons.copy_rounded, size: 18),
                      const SizedBox(width: 8),
                      Flexible(
                        child: Text(
                          phone,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            if (onShowMap != null && _hasMapCoordinates(latest))
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 0, 18, 12),
                child: OutlinedButton.icon(
                  key: Key('shop_map_detail_${latest.id}'),
                  onPressed: () => onShowMap!(latest),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: colors.brandStrong,
                    minimumSize: const Size(0, 48),
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    side: BorderSide(color: colors.borderSubtle),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  icon: const Icon(Icons.map_outlined, size: 18),
                  label: Text(
                    context.tr('Map route', 'မြေပုံလမ်းကြောင်း'),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                ),
              ),
            const Divider(height: 1),
            Expanded(
              child: sorted.isEmpty
                  ? Center(
                      child: FarmEmptyState(
                        icon: Icons.inventory_2_outlined,
                        title: context.tr(
                          'No products listed yet.',
                          'ပစ္စည်းများ မတင်ရသေးပါ။',
                        ),
                      ),
                    )
                  : ListView.separated(
                      padding: const EdgeInsets.fromLTRB(18, 14, 18, 24),
                      scrollCacheExtent: const ScrollCacheExtent.pixels(600),
                      addAutomaticKeepAlives: false,
                      itemCount: sorted.length,
                      separatorBuilder: (_, _) => const Divider(height: 22),
                      itemBuilder: (context, index) {
                        final product = sorted[index];
                        final unit = product.unit?.trim() ?? '';
                        final orderable = product.isOrderable;
                        final stock = product.stock;
                        final meta = [
                          formatMmk(product.price ?? 0),
                          if (stock != null)
                            unit.isEmpty
                                ? context.tr(
                                    '$stock in stock',
                                    'လက်ကျန် $stock',
                                  )
                                : context.tr(
                                    '$stock $unit in stock',
                                    'လက်ကျန် $stock $unit',
                                  ),
                        ].join(' · ');
                        return Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            ClipRRect(
                              borderRadius: BorderRadius.circular(12),
                              child: SizedBox.square(
                                dimension: 64,
                                child: AppwriteFileImage(
                                  fileId: product.imageFileId,
                                  remoteUrl: product.photoUrl,
                                  cacheWidth: (64 * dpr).round(),
                                  cacheHeight: (64 * dpr).round(),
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
                                    meta,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: Theme.of(context).textTheme.bodySmall
                                        ?.copyWith(
                                          color: orderable
                                              ? colors.accentHarvest
                                              : colors.textMuted,
                                          fontWeight: FontWeight.w600,
                                        ),
                                  ),
                                  const SizedBox(height: 8),
                                  FarmActionButton(
                                    buttonKey: Key('shop_buy_${product.id}'),
                                    label: orderable
                                        ? context.tr('Buy now', 'ယခုဝယ်မည်')
                                        : context.tr(
                                            'Out of stock',
                                            'လက်ကျန်မရှိ',
                                          ),
                                    icon: Icons.shopping_bag_outlined,
                                    height: 46,
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 14,
                                    ),
                                    labelStyle: const TextStyle(fontSize: 14),
                                    onPressed: orderable
                                        ? () => _buy(
                                            context,
                                            ref,
                                            product,
                                            latest,
                                          )
                                        : null,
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
        style: Theme.of(context).textTheme.labelLarge?.copyWith(
          color: context.appColors.textMuted,
          fontWeight: FontWeight.w600,
        ),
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
      key: const Key('shops_filters_sheet'),
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * 0.85,
      ),
      decoration: BoxDecoration(
        color: colors.bgSurface,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
        border: Border.all(color: colors.borderSubtle),
      ),
      child: SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(18, 10, 18, 18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Center(child: _SheetHandle()),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      context.tr(
                        'Filter & sort',
                        'စစ်ထုတ်ခြင်းနှင့် စီစဉ်ခြင်း',
                      ),
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                  ),
                  IconButton(
                    tooltip: context.tr('Close', 'ပိတ်မည်'),
                    constraints: const BoxConstraints.tightFor(
                      width: 44,
                      height: 44,
                    ),
                    padding: EdgeInsets.zero,
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              if (isProducts) ...[
                _sectionTitle(context, context.tr('Stock', 'လက်ကျန်')),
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
                      materialTapTargetSize: MaterialTapTargetSize.padded,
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
                      materialTapTargetSize: MaterialTapTargetSize.padded,
                      onSelected: (_) => setState(() => _category = null),
                    ),
                    for (final category in categories)
                      ChoiceChip(
                        label: Text(category),
                        selected: _category == category,
                        materialTapTargetSize: MaterialTapTargetSize.padded,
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
                      materialTapTargetSize: MaterialTapTargetSize.padded,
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
                      materialTapTargetSize: MaterialTapTargetSize.padded,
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
                      materialTapTargetSize: MaterialTapTargetSize.padded,
                      onSelected: (_) =>
                          setState(() => _sort = _ProductSort.priceHigh),
                    ),
                  ],
                ),
              ] else ...[
                _sectionTitle(context, context.tr('Town', 'မြို့')),
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: [
                    ChoiceChip(
                      label: Text(context.tr('All towns', 'မြို့အားလုံး')),
                      selected: _area == null,
                      materialTapTargetSize: MaterialTapTargetSize.padded,
                      onSelected: (_) => setState(() => _area = null),
                    ),
                    for (final area in areas)
                      ChoiceChip(
                        label: Text(area),
                        selected: _area == area,
                        materialTapTargetSize: MaterialTapTargetSize.padded,
                        onSelected: (_) => setState(() => _area = area),
                      ),
                  ],
                ),
              ],
              const SizedBox(height: 20),
              Row(
                children: [
                  Expanded(
                    child: FarmActionButton(
                      buttonKey: const Key('reset_filters_button'),
                      label: context.tr('Reset', 'ပြန်လည်သတ်မှတ်'),
                      variant: FarmButtonVariant.outline,
                      height: 52,
                      onPressed: () => setState(() {
                        _category = null;
                        _area = null;
                        _inStockOnly = false;
                        _sort = _ProductSort.recommended;
                      }),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: FarmActionButton(
                      buttonKey: const Key('apply_filters_button'),
                      label: context.tr('Apply', 'အသုံးပြုမည်'),
                      height: 54,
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

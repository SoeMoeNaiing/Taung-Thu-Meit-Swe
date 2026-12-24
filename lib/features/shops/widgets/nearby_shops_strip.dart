import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/i18n/l10n_ext.dart';
import '../../../core/services/location/location_provider.dart';
import '../../../core/services/location/myanmar_locations.dart';
import '../../../core/services/shops/nearby_shops_service.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/farm_ui_kit.dart';

/// Compact horizontal strip of top-ranked verified shops near the resolved
/// location. Shared by the Home "Today" card and the Shops tab.
class NearbyShopsStrip extends ConsumerWidget {
  const NearbyShopsStrip({
    super.key,
    this.onShopTap,
    this.maxItems = kDefaultNearbyShopLimit,
  });

  final ValueChanged<NearbyShop>? onShopTap;
  final int maxItems;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.appColors;
    final nearbyAsync = ref.watch(nearbyShopsProvider);
    final location = ref.watch(farmLocationControllerProvider).location;
    final place = farmLocationPlaceLabel(
      location,
      isMyanmar: context.isMyanmar,
    );

    return Column(
      key: const Key('nearby_shops_strip'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            FarmIconBadge(
              icon: Icons.storefront_outlined,
              size: 28,
              iconSize: 15,
              radius: 9,
              background: colors.leafMist50,
              foreground: colors.brandPrimary,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                context.tr('Top shops near $place', '$place အနီး ဆိုင်များ'),
                key: const Key('nearby_shops_title'),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.titleSmall?.copyWith(
                  color: colors.textMain,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        nearbyAsync.when(
          data: (shops) {
            final visible = shops.take(maxItems).toList(growable: false);
            if (visible.isEmpty) {
              return Text(
                context.tr(
                  'Verified farm shops will appear here once loaded.',
                  'အတည်ပြုထားသော လယ်ယာဆိုင်များ ရရှိလာပါက ဤနေရာတွင် ပြပါမည်။',
                ),
                style: Theme.of(context).textTheme.bodySmall
                    ?.copyWith(color: colors.textMuted),
              );
            }
            return SizedBox(
              height: 96,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: visible.length,
                separatorBuilder: (_, _) => const SizedBox(width: 10),
                itemBuilder: (context, index) {
                  final item = visible[index];
                  final tap = onShopTap;
                  return _NearbyShopCard(
                    item: item,
                    onTap: tap == null ? null : () => tap(item),
                  );
                },
              ),
            );
          },
          loading: () => SizedBox(
            height: 96,
            child: Align(
              alignment: Alignment.centerLeft,
              child: SizedBox(
                width: 120,
                child: LinearProgressIndicator(
                  minHeight: 4,
                  color: colors.brandPrimary,
                  backgroundColor: colors.leafMint200,
                ),
              ),
            ),
          ),
          error: (_, _) => Text(
            context.tr(
              'Nearby shops are unavailable right now.',
              'အနီးအနားဆိုင်များကို ယခု မရနိုင်ပါ။',
            ),
            style: Theme.of(context).textTheme.bodySmall
                ?.copyWith(color: colors.textMuted),
          ),
        ),
      ],
    );
  }
}

class _NearbyShopCard extends StatelessWidget {
  const _NearbyShopCard({required this.item, this.onTap});

  final NearbyShop item;
  final VoidCallback? onTap;

  String _distanceLabel(BuildContext context, double km) {
    if (km < 1) {
      return context.tr(
        '${(km * 1000).round()} m',
        'မီတာ ${(km * 1000).round()}',
      );
    }
    return context.tr(
      '${km.toStringAsFixed(1)} km',
      '${km.toStringAsFixed(1)} ကီလိုမီတာ',
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final distance = item.distanceKm;
    final place = (item.shop.township ?? item.shop.city ?? '').trim();
    final stockLabel = item.inStockCount > 0
        ? context.tr(
            '${item.inStockCount} in stock',
            'လက်ကျန် ${item.inStockCount}',
          )
        : context.tr('No stock', 'လက်ကျန်မရှိ');
    final distanceLabel = distance != null && distance < 500
        ? _distanceLabel(context, distance)
        : null;
    final meta = [
      if (distanceLabel != null) distanceLabel else if (place.isNotEmpty) place,
      stockLabel,
    ].join(' · ');

    return SizedBox(
      width: 196,
      child: Material(
        key: Key('nearby_shop_${item.shop.id}'),
        color: colors.leafSurfaceAlt,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(color: colors.borderSubtle),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    FarmIconBadge(
                      icon: Icons.storefront_outlined,
                      size: 26,
                      iconSize: 14,
                      radius: 8,
                      background: colors.brandTint,
                      foreground: colors.brandPrimary,
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        item.shop.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.titleSmall?.copyWith(
                          color: colors.textMain,
                          fontSize: 14,
                          height: 1.25,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
                const Spacer(),
                Text(
                  meta,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.bodySmall
                      ?.copyWith(fontSize: 12, color: colors.textMuted),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

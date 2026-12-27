import 'package:appwrite/appwrite.dart' show AppwriteException;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../i18n/l10n_ext.dart';
import '../i18n/locale_controller.dart';
import '../services/auth/session_provider.dart';
import '../services/disease/disease_data_service.dart';
import '../services/location/location_provider.dart';
import '../services/shops/farmer_phone.dart';
import '../services/shops/shop_order_repository.dart';
import '../services/sync/sync_hooks.dart';
import '../theme/app_theme.dart';
import 'appwrite_file_image.dart';
import 'farm_ui_kit.dart';

String formatMmk(num amount) {
  final rounded = amount.round().toString();
  final negative = rounded.startsWith('-');
  final digits = negative ? rounded.substring(1) : rounded;
  final buffer = StringBuffer();
  for (var i = 0; i < digits.length; i++) {
    if (i > 0 && (digits.length - i) % 3 == 0) buffer.write(',');
    buffer.write(digits[i]);
  }
  return '${negative ? '-' : ''}${buffer.toString()} MMK';
}

/// Opens the shared buy flow for [product] at [shop].
/// Resolves to `true` when an order was placed so callers can refresh stock.
Future<bool?> showProductBuySheet(
  BuildContext context, {
  required Product product,
  required Shop shop,
  String? initialPhone,
}) {
  return showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    builder: (_) => _ProductBuySheet(
      product: product,
      shop: shop,
      initialPhone: initialPhone,
    ),
  );
}

class _ProductBuySheet extends ConsumerStatefulWidget {
  const _ProductBuySheet({
    required this.product,
    required this.shop,
    this.initialPhone,
  });

  final Product product;
  final Shop shop;
  final String? initialPhone;

  @override
  ConsumerState<_ProductBuySheet> createState() => _ProductBuySheetState();
}

class _ProductBuySheetState extends ConsumerState<_ProductBuySheet> {
  final _phone = TextEditingController();
  int _quantity = 1;
  bool _busy = false;
  bool _placed = false;
  bool _queued = false;
  String? _error;
  String? _orderId;
  int _placedTotal = 0;
  int _placedQuantity = 1;
  String _placedPhone = '';
  final _phoneFocus = FocusNode();

  Product get product => widget.product;
  int? get _maxQuantity =>
      product.stock != null && product.stock! > 0 ? product.stock : null;
  bool get _canBuy => product.isOrderable && product.price != null;

  @override
  void initState() {
    super.initState();
    final saved = ref
        .read(sharedPreferencesProvider)
        .getString(kFarmerPhonePrefsKey);
    _phone.text = (widget.initialPhone ?? saved ?? '').trim();
  }

  @override
  void dispose() {
    _phoneFocus.dispose();
    _phone.dispose();
    super.dispose();
  }

  void _changeQuantity(int delta) {
    final next = _quantity + delta;
    final max = _maxQuantity;
    if (next < 1) return;
    if (max != null && next > max) return;
    setState(() => _quantity = next);
  }

  String _friendlyError(Object error) {
    if (error is OrderException) {
      final my = context.isMyanmar;
      return switch (error.code) {
        'out_of_stock' =>
          my
              ? 'လက်ကျန် ပစ္စည်းမလုံလောက်တော့ပါ။'
              : 'Not enough stock left for this order.',
        'unavailable' =>
          my
              ? 'ဤပစ္စည်းကို ယခု မရနိုင်တော့ပါ။'
              : 'This product is no longer available.',
        'shop_changed' =>
          my
              ? 'ဆိုင်အချက်အလက် ပြောင်းလဲသွားပါသည်။ ပြန်စမ်းပါ။'
              : 'Shop details changed. Please refresh and try again.',
        'missing_user' =>
          my
              ? 'သင့်တောင်သူအချက်အလက် မအသင့်ဖြစ်သေးပါ။'
              : 'Your farmer profile is not ready yet.',
        'invalid_quantity' =>
          my ? 'အနည်းဆုံး ၁ ခု ရွေးပါ။' : 'Choose at least 1 item.',
        'missing_phone' || 'invalid_phone' =>
          my
              ? 'ဆိုင်မှ ဆက်သွယ်နိုင်ရန် မှန်ကန်သော ဖုန်းနံပါတ် ထည့်ပါ။'
              : 'Enter a valid phone number so the shop can contact you.',
        'rate_limited' =>
          my ? 'အော်ဒါများ အလွန်များနေပါသည်။ ခဏစောင့်ပြီး ထပ်စမ်းပါ။' : 'Too many orders in a short time. Please wait a moment and try again.',
        'queue_full' =>
          my
              ? 'အော့ဖ်လိုင်း အော်ဒါများ ပြည့်နေပါသည်။ အင်တာနက်ချိတ်ပြီး ထပ်စမ်းပါ။'
              : 'Too many orders are waiting to sync. Connect to the internet and try again.',
        _ =>
          my
              ? 'အော်ဒါမတင်နိုင်ပါ။ ထပ်စမ်းပါ။'
              : 'Could not place the order. Please try again.',
      };
    }
    if (error is AppwriteException) {
      return context.tr(
        'Could not reach the shop service. Check your connection and try again.',
        'ဆိုင်ဝန်ဆောင်မှုကို မချိတ်ဆက်နိုင်ပါ။ အင်တာနက် စစ်ဆေးပြီး ထပ်စမ်းပါ။',
      );
    }
    return context.tr(
      'Could not place the order. Please try again.',
      'အော်ဒါမတင်နိုင်ပါ။ ထပ်စမ်းပါ။',
    );
  }

  Future<void> _placeOrder() async {
    if (_busy || _placed) return;
    final price = product.price;
    if (!_canBuy || price == null) {
      setState(
        () => _error = context.tr(
          product.isOutOfStock
              ? 'This product is out of stock.'
              : 'This product cannot be ordered right now.',
          product.isOutOfStock
              ? 'ဤပစ္စည်း လက်ကျန်ကုန်သွားပါပြီ။'
              : 'ဤပစ္စည်းကို ယခု မမှာယူနိုင်ပါ။',
        ),
      );
      return;
    }
    final phone = normalizeFarmerPhone(_phone.text);
    if (phone == null) {
      setState(
        () => _error = context.tr(
          'Enter a valid phone number so the shop can contact you.',
          'ဆိုင်မှ ဆက်သွယ်နိုင်ရန် မှန်ကန်သော ဖုန်းနံပါတ် ထည့်ပါ။',
        ),
      );
      _phoneFocus.requestFocus();
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final userId = ref.read(currentUserIdProvider);
      final location = ref.read(farmLocationControllerProvider).location;
      final placed = await ref
          .read(shopOrderRepositoryProvider)
          .placeOrderReceipt(
            userId: userId,
            shop: widget.shop,
            product: product,
            location: location,
            farmerPhone: phone,
            quantity: _quantity,
          );
      final prefs = ref.read(sharedPreferencesProvider);
      final previousPhone = (prefs.getString(kFarmerPhonePrefsKey) ?? '')
          .trim();
      await prefs.setString(kFarmerPhonePrefsKey, phone);
      if (phone != previousPhone) {
        markProfileChangedFromWidget(ref);
      }
      if (placed.queued) {
        requestSyncFromWidget(ref, const SyncRequest(orders: true));
      }
      if (!mounted) return;
      setState(() {
        _busy = false;
        _placed = true;
        _queued = placed.queued;
        _orderId = placed.orderId;
        _placedQuantity = placed.quantity;
        _placedTotal = placed.totalMmk;
        _placedPhone = phone;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = _friendlyError(error);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final maxHeight = MediaQuery.sizeOf(context).height * 0.9;

    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: Container(
        constraints: BoxConstraints(maxHeight: maxHeight),
        decoration: BoxDecoration(
          color: colors.bgSurface,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
          border: Border.all(color: colors.borderSubtle),
        ),
        child: SafeArea(
          top: false,
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 10, 20, 20),
            child: _placed ? _buildSuccess(context) : _buildForm(context),
          ),
        ),
      ),
    );
  }

  Widget _buildForm(BuildContext context) {
    final colors = context.appColors;
    final price = product.price ?? 0;
    final total = (price * _quantity).round();
    final max = _maxQuantity;
    final canIncrease = _canBuy && (max == null || _quantity < max);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Center(
          child: Container(
            width: 42,
            height: 4,
            decoration: BoxDecoration(
              color: colors.borderSubtle,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
        ),
        const SizedBox(height: 16),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(14),
              child: SizedBox.square(
                dimension: 72,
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
                    context.tr('Buy product', 'ပစ္စည်းဝယ်ရန်'),
                    style: Theme.of(context).textTheme.labelMedium?.copyWith(
                      color: colors.brandPrimary,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    product.name,
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const SizedBox(height: 4),
                  Text(
                    widget.shop.name,
                    style: Theme.of(context).textTheme.bodySmall
                        ?.copyWith(color: colors.textMuted),
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: colors.leafSurfaceAlt,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: colors.borderSubtle),
          ),
          child: Column(
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      context.tr('Unit price', 'တစ်ခုဈေးနှုန်း'),
                      style: Theme.of(context).textTheme.bodySmall
                          ?.copyWith(color: colors.textMuted),
                    ),
                  ),
                  Text(
                    formatMmk(price),
                    style: Theme.of(context).textTheme.titleSmall?.copyWith(
                      color: colors.accentHarvest,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          context.tr('Quantity', 'အရေအတွက်'),
                          style: Theme.of(context).textTheme.titleSmall,
                        ),
                        Text(
                          max != null
                              ? context.tr('$max in stock', 'လက်ကျန် $max ခု')
                              : product.isOrderable
                              ? context.tr('In stock', 'လက်ကျန်ရှိ')
                              : context.tr('Out of stock', 'လက်ကျန်မရှိ'),
                          style: Theme.of(context).textTheme.bodySmall
                              ?.copyWith(
                                color: product.isOrderable
                                    ? colors.textMuted
                                    : Theme.of(context).colorScheme.error,
                              ),
                        ),
                      ],
                    ),
                  ),
                  _QtyButton(
                    icon: Icons.remove,
                    tooltip: context.tr('Decrease quantity', 'အရေအတွက် လျှော့'),
                    onPressed: (_busy || _quantity <= 1)
                        ? null
                        : () => _changeQuantity(-1),
                  ),
                  SizedBox(
                    width: 48,
                    child: Text(
                      '$_quantity',
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                  ),
                  _QtyButton(
                    icon: Icons.add,
                    tooltip: context.tr('Increase quantity', 'အရေအတွက် တိုး'),
                    onPressed: (_busy || !canIncrease)
                        ? null
                        : () => _changeQuantity(1),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        TextField(
          controller: _phone,
          focusNode: _phoneFocus,
          enabled: !_busy,
          keyboardType: TextInputType.phone,
          textInputAction: TextInputAction.next,
          autofillHints: const [AutofillHints.telephoneNumber],
          inputFormatters: [
            FilteringTextInputFormatter.allow(RegExp(r'[0-9+\-\s၀-၉]')),
          ],
          decoration: InputDecoration(
            labelText: context.tr('Phone number *', 'ဖုန်းနံပါတ် *'),
            helperText: context.tr(
              'Required — the shop will call this number to confirm.',
              'မဖြစ်မနေ — ဆိုင်မှ အတည်ပြုရန် ဤနံပါတ်သို့ ဆက်သွယ်ပါမည်။',
            ),
            prefixIcon: const Icon(Icons.phone_outlined),
          ),
        ),
        const SizedBox(height: 14),
        if (_error != null) ...[
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Theme.of(context).colorScheme.errorContainer
                  .withValues(alpha: 0.55),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  Icons.error_outline,
                  size: 20,
                  color: Theme.of(context).colorScheme.error,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    _error!,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.onErrorContainer,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
        ],
        Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    context.tr('Total', 'စုစုပေါင်း'),
                    style: Theme.of(context).textTheme.bodySmall
                        ?.copyWith(color: colors.textMuted),
                  ),
                  Text(
                    formatMmk(total),
                    style: Theme.of(context).textTheme.titleLarge?.copyWith(
                      color: colors.accentHarvest,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            SizedBox(
              height: 54,
              child: FilledButton.icon(
                onPressed: (_busy || !_canBuy) ? null : _placeOrder,
                style: FilledButton.styleFrom(
                  minimumSize: const Size(0, 54),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                icon: _busy
                    ? SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Theme.of(context).colorScheme.onPrimary,
                        ),
                      )
                    : const Icon(Icons.shopping_bag_outlined, size: 20),
                label: Text(
                  _busy
                      ? context.tr('Placing order…', 'အော်ဒါတင်နေသည်…')
                      : context.tr('Place order', 'အော်ဒါတင်မည်'),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Text(
          context.tr(
            'Stock updates automatically after checkout.',
            'ဝယ်ယူပြီးပါက လက်ကျန်ကို အလိုအလျောက် နုတ်ပါမည်။',
          ),
          style: Theme.of(context).textTheme.bodySmall
              ?.copyWith(color: colors.textMuted),
        ),
      ],
    );
  }

  Widget _buildSuccess(BuildContext context) {
    final colors = context.appColors;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        const SizedBox(height: 12),
        Center(
          child: FarmIconBadge(
            icon: _queued ? Icons.cloud_off_rounded : Icons.check_rounded,
            size: 68,
            iconSize: 38,
            radius: 20,
            background: _queued ? colors.accentHarvestTint : colors.brandTint,
            foreground: _queued ? colors.accentHarvest : colors.brandPrimary,
          ),
        ),
        const SizedBox(height: 14),
        Text(
          _queued
              ? context.tr(
                  'Order saved offline',
                  'အော့ဖ်လိုင်းတွင် အော်ဒါ သိမ်းပြီးပါပြီ',
                )
              : context.tr('Order placed!', 'အော်ဒါ တင်ပြီးပါပြီ!'),
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.titleLarge,
        ),
        const SizedBox(height: 6),
        Text(
          _queued
              ? context.tr(
                  'Your order will be sent to the shop automatically when you are back online.',
                  'အင်တာနက် ပြန်ရသောအခါ အော်ဒါကို ဆိုင်သို့ အလိုအလျောက် ပို့ပေးပါမည်။',
                )
              : context.tr(
                  'The shop will confirm your order. Stock has been updated.',
                  'ဆိုင်မှ အော်ဒါကို အတည်ပြုပါမည်။ လက်ကျန်ကို နုတ်ပြီးပါပြီ။',
                ),
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.bodyMedium
              ?.copyWith(color: colors.textMuted),
        ),
        const SizedBox(height: 16),
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: colors.leafSurfaceAlt,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: colors.borderSubtle),
          ),
          child: Column(
            children: [
              _SuccessRow(
                label: context.tr('Product', 'ပစ္စည်း'),
                value: product.name,
              ),
              const SizedBox(height: 8),
              _SuccessRow(
                label: context.tr('Shop', 'ဆိုင်'),
                value: widget.shop.name,
              ),
              const SizedBox(height: 8),
              _SuccessRow(
                label: context.tr('Quantity', 'အရေအတွက်'),
                value: '$_placedQuantity',
              ),
              const SizedBox(height: 8),
              _SuccessRow(
                label: context.tr('Phone', 'ဖုန်းနံပါတ်'),
                value: _placedPhone,
              ),
              const SizedBox(height: 8),
              _SuccessRow(
                label: context.tr('Total', 'စုစုပေါင်း'),
                value: formatMmk(_placedTotal),
                emphasize: true,
              ),
              if (_orderId != null) ...[
                const SizedBox(height: 8),
                _SuccessRow(
                  label: context.tr('Order ref', 'အော်ဒါ ကိုးကား'),
                  value: _orderId!,
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 16),
        FarmActionButton(
          label: context.tr('View my orders', 'ကျွန်ုပ်၏ အော်ဒါများ'),
          icon: Icons.receipt_long_outlined,
          height: 54,
          onPressed: () {
            final router = GoRouter.of(context);
            Navigator.of(context).pop(true);
            router.push('/orders');
          },
        ),
        const SizedBox(height: 8),
        FarmActionButton(
          label: context.tr('Keep browsing', 'ဆက်လက်ကြည့်ရှုမည်'),
          variant: FarmButtonVariant.text,
          height: 48,
          onPressed: () => Navigator.of(context).pop(true),
        ),
      ],
    );
  }
}

class _QtyButton extends StatelessWidget {
  const _QtyButton({
    required this.icon,
    required this.tooltip,
    required this.onPressed,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    return IconButton(
      onPressed: onPressed,
      tooltip: tooltip,
      icon: Icon(icon, size: 22),
      style: IconButton.styleFrom(
        backgroundColor: colors.brandTint,
        foregroundColor: colors.brandPrimary,
        disabledBackgroundColor: colors.bgPage,
        disabledForegroundColor: colors.textMuted.withValues(alpha: 0.5),
        minimumSize: const Size(46, 46),
        maximumSize: const Size(46, 46),
        padding: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(color: colors.borderSubtle),
        ),
      ),
    );
  }
}

class _SuccessRow extends StatelessWidget {
  const _SuccessRow({
    required this.label,
    required this.value,
    this.emphasize = false,
  });

  final String label;
  final String value;
  final bool emphasize;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: Theme.of(context).textTheme.bodySmall
              ?.copyWith(color: colors.textMuted),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Text(
            value,
            textAlign: TextAlign.right,
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
              fontWeight: emphasize ? FontWeight.w600 : FontWeight.w600,
              color: emphasize ? colors.brandPrimary : colors.textMain,
            ),
          ),
        ),
      ],
    );
  }
}

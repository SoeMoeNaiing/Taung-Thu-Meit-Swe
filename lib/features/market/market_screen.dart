import 'package:appwrite/models.dart' as models;
import 'package:appwrite/appwrite.dart' show AppwriteException;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';

import '../../core/theme/app_theme.dart';
import '../../core/services/location/location_provider.dart';
import 'market_repository.dart';
import 'seller_location.dart';

extension on BuildContext {
  String tr(String en, String my) =>
      Localizations.localeOf(this).languageCode == 'my' ? my : en;
  String? marketLocation(Map<String, dynamic> data) => locationLabel(
    data,
    myanmar: Localizations.localeOf(this).languageCode == 'my',
  );

  String? accessIssue(Object? error) {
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
  const MarketBanner({super.key, required this.onTap, this.sell = false});
  final VoidCallback onTap;
  final bool sell;
  @override
  Widget build(BuildContext context) {
    final t = context.tr;
    return Material(
      color: context.appColors.brandPrimary,
      borderRadius: BorderRadius.circular(24),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(18),
          child: Row(
            children: [
              const Icon(
                Icons.agriculture_rounded,
                color: Color(0xffffd478),
                size: 46,
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      sell
                          ? t('Sell your harvest', 'သီးနှံရောင်းမည်')
                          : t('Farmers’ market', 'တောင်သူဈေးကွက်'),
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.bold,
                        fontSize: 19,
                      ),
                    ),
                    Text(
                      sell
                          ? '၁ တင်း = ၁၅ ပိဿာ'
                          : t(
                              'Browse crops or sell yours',
                              'သီးနှံများ ဝယ်ယူရန်၊ ရောင်းချရန်',
                            ),
                      style: const TextStyle(color: Color(0xffdaf3de)),
                    ),
                  ],
                ),
              ),
              CircleAvatar(
                backgroundColor: const Color(0xffffd478),
                foregroundColor: context.appColors.textMain,
                child: Icon(sell ? Icons.add : Icons.arrow_forward),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

final _photoProvider = FutureProvider.autoDispose.family<Uint8List, String>(
  (ref, id) => ref.watch(marketProvider).photo(id),
);

class MarketScreen extends ConsumerWidget {
  const MarketScreen({super.key, this.onlyMine = false});
  final bool onlyMine;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = context.tr;
    final listings = ref.watch(listingsProvider);
    final repo = ref.watch(marketProvider);
    final allRows = listings.value ?? [];
    final rows = onlyMine
        ? allRows.where(repo.owns).toList(growable: false)
        : allRows;
    return RefreshIndicator(
      onRefresh: () async {
        ref.invalidate(listingsProvider);
        await ref
            .read(listingsProvider.future)
            .then<void>((_) {}, onError: (_) {});
      },
      child: ListView.builder(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(16),
        itemCount: 2 + rows.length,
        itemBuilder: (context, index) {
          if (index == 0) {
            if (onlyMine) return const SizedBox.shrink();
            return MarketBanner(
              sell: true,
              onTap: () async {
                final saved = await Navigator.of(context).push<bool>(
                  MaterialPageRoute(builder: (_) => const SellScreen()),
                );
                if (context.mounted && saved == true) {
                  ref.invalidate(listingsProvider);
                  context.message(
                    'Listing published',
                    'ရောင်းရန် တင်ပြီးပါပြီ',
                  );
                }
              },
            );
          }
          if (index == 1) {
            return Padding(
              padding: const EdgeInsets.symmetric(vertical: 18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    onlyMine
                        ? t(
                            'Your listings (${rows.length})',
                            'သင်တင်ထားသော သီးနှံများ (${rows.length})',
                          )
                        : t('Latest produce', 'အသစ်တင်ထားသော သီးနှံများ'),
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                  const SizedBox(height: 10),
                  if (listings.isLoading)
                    const LinearProgressIndicator()
                  else if (listings.hasError)
                    OutlinedButton.icon(
                      onPressed: () => ref.invalidate(listingsProvider),
                      icon: const Icon(Icons.refresh),
                      label: Text(
                        context.accessIssue(listings.error) ??
                            t(
                              'Couldn’t load listings. Retry',
                              'မရရှိပါ။ ထပ်ကြိုးစားပါ',
                            ),
                      ),
                    )
                  else if (rows.isEmpty)
                    Text(
                      onlyMine
                          ? t(
                              'You haven’t posted yet. Sell your harvest from Market.',
                              'ပို့စ်မတင်ရသေးပါ။ ဈေးကွက်တွင် သင့်သီးနှံကို ရောင်းရန် တင်နိုင်ပါသည်။',
                            )
                          : t(
                              'No produce for sale yet. Add the first listing above.',
                              'ရောင်းရန် သီးနှံမရှိသေးပါ။ အပေါ်မှ စတင်တင်နိုင်ပါသည်။',
                            ),
                    ),
                ],
              ),
            );
          }
          final row = rows[index - 2], data = row.data;
          final isOwnPost = repo.owns(row);
          final dry = data['condition'] == 'dry';
          final unit = data['price_unit'] == 'tin' ? Unit.tin : Unit.viss;
          return Padding(
            padding: const EdgeInsets.only(bottom: 14),
            child: Card(
              clipBehavior: Clip.antiAlias,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (isOwnPost)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 8,
                      ),
                      color: context.appColors.brandTint,
                      child: Row(
                        children: [
                          Icon(
                            Icons.verified_user_outlined,
                            size: 18,
                            color: context.appColors.brandPrimary,
                          ),
                          const SizedBox(width: 8),
                          Text(
                            t('Your post', 'သင်တင်ထားသော ပို့စ်'),
                            style: TextStyle(
                              color: context.appColors.brandPrimary,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                    ),
                  SizedBox(
                    height: 190,
                    child: Consumer(
                      builder: (context, ref, _) => ref
                          .watch(_photoProvider(listingPhoto(row)))
                          .when(
                            data: (bytes) => Image.memory(
                              bytes,
                              fit: BoxFit.cover,
                              cacheWidth: 900,
                              errorBuilder: (_, _, _) =>
                                  const Icon(Icons.broken_image_outlined),
                            ),
                            error: (_, _) =>
                                const Icon(Icons.broken_image_outlined),
                            loading: () => const Center(
                              child: CircularProgressIndicator(),
                            ),
                          ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                data['product'],
                                style: Theme.of(context).textTheme.titleLarge,
                              ),
                            ),
                            Chip(
                              avatar: Icon(
                                dry
                                    ? Icons.wb_sunny_outlined
                                    : Icons.water_drop_outlined,
                                size: 18,
                              ),
                              label: Text(
                                dry ? t('Dry', 'အခြောက်') : t('Wet', 'အစို'),
                              ),
                              backgroundColor: dry
                                  ? context.appColors.accentHarvestTint
                                  : context.appColors.accentInfoTint,
                              side: BorderSide.none,
                            ),
                          ],
                        ),
                        Text(
                          '${data["price_mmk"]} ကျပ် / ${unit.label}',
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 18,
                            color: context.appColors.brandPrimary,
                          ),
                        ),
                        Text(weights(data['quantity_viss'])),
                        if (data['seller_name'] case final String seller)
                          _Detail(icon: Icons.person_outline, text: seller),
                        if (context.marketLocation(data)
                            case final String place)
                          _Detail(
                            icon: Icons.location_on_outlined,
                            text: place,
                          ),
                        const Divider(),
                        Row(
                          children: [
                            Expanded(
                              child: TextButton.icon(
                                icon: const Icon(Icons.copy, size: 18),
                                label: Text(data['contact']),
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
                            if (repo.owns(row))
                              IconButton(
                                tooltip: t('Edit listing', 'ပြင်ဆင်ရန်'),
                                icon: const Icon(Icons.edit_outlined),
                                onPressed: () async {
                                  final saved = await Navigator.of(context)
                                      .push<bool>(
                                        MaterialPageRoute(
                                          builder: (_) =>
                                              SellScreen(existing: row),
                                        ),
                                      );
                                  if (context.mounted && saved == true) {
                                    ref.invalidate(listingsProvider);
                                    context.message(
                                      'Listing updated',
                                      'ပြင်ဆင်ပြီးပါပြီ',
                                    );
                                  }
                                },
                              ),
                            if (repo.owns(row))
                              IconButton(
                                tooltip: t('Remove listing', 'ဖယ်ရှားရန်'),
                                icon: const Icon(Icons.delete_outline),
                                onPressed: () async {
                                  final remove = await showDialog<bool>(
                                    context: context,
                                    builder: (c) => AlertDialog(
                                      title: Text(
                                        t(
                                          'Remove listing and photo?',
                                          'သီးနှံနှင့် ဓာတ်ပုံကို ဖျက်မလား။',
                                        ),
                                      ),
                                      actions: [
                                        TextButton(
                                          onPressed: () => Navigator.pop(c),
                                          child: Text(
                                            t('Cancel', 'မလုပ်တော့ပါ'),
                                          ),
                                        ),
                                        FilledButton(
                                          onPressed: () =>
                                              Navigator.pop(c, true),
                                          child: Text(t('Remove', 'ဖျက်မည်')),
                                        ),
                                      ],
                                    ),
                                  );
                                  if (remove != true) return;
                                  try {
                                    await repo.remove(row);
                                  } on PhotoCleanupFailed {
                                    if (context.mounted) {
                                      context.message(
                                        'Listing removed, but photo cleanup failed.',
                                        'ကြော်ငြာကို ဖျက်ပြီးပါပြီ။ ဓာတ်ပုံကို ဖျက်၍မရပါ။',
                                      );
                                    }
                                  } catch (_) {
                                    if (context.mounted) {
                                      context.message(
                                        'Couldn’t finish removal',
                                        'ဖျက်၍မရပါ',
                                      );
                                    }
                                  }
                                  if (context.mounted) {
                                    ref.invalidate(listingsProvider);
                                  }
                                },
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          );
        },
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
    padding: const EdgeInsets.only(top: 8),
    child: Row(
      children: [
        Icon(icon, size: 20, color: context.appColors.brandPrimary),
        const SizedBox(width: 8),
        Expanded(child: Text(text)),
      ],
    ),
  );
}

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
        'ဈေးနှုန်း ၁ မှ ၁၀၀၀၀၀၀၀၀၀ ကျပ်အတွင်း ထည့်ပါ',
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
  @override
  Widget build(BuildContext context) {
    final t = context.tr;
    final quantity = stock(amount.text, stockUnit), mmk = price(rate.text);
    final place = context.marketLocation(
      selectedLocation(ref.watch(farmLocationControllerProvider)),
    );
    return PopScope(
      canPop: !busy,
      child: Scaffold(
        appBar: AppBar(
          title: Text(
            editing
                ? t('Edit listing', 'ကြော်ငြာ ပြင်ဆင်ရန်')
                : t('Sell your harvest', 'သီးနှံရောင်းမည်'),
          ),
        ),
        body: SafeArea(
          child: AbsorbPointer(
            absorbing: busy,
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 580),
                child: ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    Card(
                      clipBehavior: Clip.antiAlias,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          if (bytes != null)
                            Image.memory(
                              bytes!,
                              height: 200,
                              fit: BoxFit.cover,
                              errorBuilder: (_, _, _) =>
                                  const Icon(Icons.broken_image),
                            )
                          else if (widget.existing case final models.Row row)
                            SizedBox(
                              height: 200,
                              child: ref
                                  .watch(_photoProvider(listingPhoto(row)))
                                  .when(
                                    data: (image) => Image.memory(
                                      image,
                                      fit: BoxFit.cover,
                                      cacheWidth: 900,
                                      errorBuilder: (_, _, _) => const Icon(
                                        Icons.broken_image_outlined,
                                      ),
                                    ),
                                    error: (_, _) =>
                                        const Icon(Icons.broken_image_outlined),
                                    loading: () => const Center(
                                      child: CircularProgressIndicator(),
                                    ),
                                  ),
                            )
                          else
                            Container(
                              height: 110,
                              color: context.appColors.brandTint,
                              child: Icon(
                                Icons.add_photo_alternate_outlined,
                                size: 50,
                                color: context.appColors.brandPrimary,
                              ),
                            ),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                            children: [
                              TextButton.icon(
                                onPressed: () => pick(ImageSource.camera),
                                icon: const Icon(Icons.photo_camera_outlined),
                                label: Text(t('Camera', 'ကင်မရာ')),
                              ),
                              TextButton.icon(
                                onPressed: () => pick(ImageSource.gallery),
                                icon: const Icon(Icons.photo_library_outlined),
                                label: Text(t('Gallery', 'ဓာတ်ပုံများ')),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),
                    TextField(
                      controller: name,
                      maxLength: 80,
                      decoration: InputDecoration(
                        labelText: t('Product name', 'သီးနှံအမည်'),
                        counterText: '',
                      ),
                    ),
                    const SizedBox(height: 14),
                    SegmentedButton<String>(
                      segments: [
                        ButtonSegment(
                          value: 'dry',
                          icon: const Icon(Icons.sunny),
                          label: Text(t('Dry', 'အခြောက်')),
                        ),
                        ButtonSegment(
                          value: 'wet',
                          icon: const Icon(Icons.water_drop),
                          label: Text(t('Wet', 'အစို')),
                        ),
                      ],
                      selected: {?condition},
                      emptySelectionAllowed: true,
                      onSelectionChanged: (s) =>
                          setState(() => condition = s.firstOrNull),
                    ),
                    const SizedBox(height: 20),
                    TextField(
                      controller: rate,
                      keyboardType: TextInputType.number,
                      onChanged: (_) => setState(() {}),
                      decoration: InputDecoration(
                        labelText: t('Price (MMK)', 'ဈေးနှုန်း (ကျပ်)'),
                        suffixText: '/ ၁ ${priceUnit.label}',
                      ),
                    ),
                    units(priceUnit, (u) => priceUnit = u),
                    const SizedBox(height: 16),
                    TextField(
                      controller: amount,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      onChanged: (_) => setState(() {}),
                      decoration: InputDecoration(
                        labelText: t('Available quantity', 'ရောင်းမည့် ပမာဏ'),
                        suffixText: stockUnit.label,
                      ),
                    ),
                    units(stockUnit, (u) => stockUnit = u),
                    const SizedBox(height: 10),
                    Card(
                      color: context.appColors.accentHarvestTint,
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          children: [
                            Text(
                              quantity == null
                                  ? '၁ တင်း = ၁၅ ပိဿာ'
                                  : weights(quantity),
                            ),
                            if (quantity != null && mmk != null)
                              Text(
                                '${t("Estimated total", "ခန့်မှန်း စုစုပေါင်း")}  ${(quantity * mmk / priceUnit.weight).round()} ကျပ်',
                                style: Theme.of(context).textTheme.titleMedium,
                              ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    TextField(
                      controller: seller,
                      maxLength: 80,
                      textCapitalization: TextCapitalization.words,
                      autofillHints: const [AutofillHints.name],
                      textInputAction: TextInputAction.next,
                      decoration: InputDecoration(
                        prefixIcon: const Icon(Icons.person_outline),
                        labelText: t('Seller name *', 'ရောင်းသူအမည် *'),
                        counterText: '',
                      ),
                    ),
                    const SizedBox(height: 16),
                    TextField(
                      controller: phone,
                      keyboardType: TextInputType.phone,
                      decoration: InputDecoration(
                        labelText: t('Seller phone', 'ရောင်းသူ ဖုန်းနံပါတ်'),
                      ),
                    ),
                    const SizedBox(height: 10),
                    Card(
                      color: context.appColors.brandTint,
                      child: Padding(
                        padding: const EdgeInsets.all(14),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              t(
                                'Saved farm location',
                                'သိမ်းထားသော လယ်ယာတည်နေရာ',
                              ),
                              style: Theme.of(context).textTheme.titleSmall,
                            ),
                            if (editing &&
                                context.marketLocation(widget.existing!.data) !=
                                    null)
                              SwitchListTile(
                                contentPadding: EdgeInsets.zero,
                                title: Text(
                                  t(
                                    'Use latest saved location',
                                    'နောက်ဆုံး သိမ်းထားသော တည်နေရာသုံးမည်',
                                  ),
                                ),
                                value: useLatestLocation,
                                onChanged: (v) =>
                                    setState(() => useLatestLocation = v),
                              ),
                            _Detail(
                              icon: Icons.location_on_outlined,
                              text:
                                  place ??
                                  t(
                                    'No location saved',
                                    'တည်နေရာ မသိမ်းရသေးပါ',
                                  ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                    Text(
                      t(
                        'Everyone in the market can see your name, phone number, photo and the location shown above.',
                        'ဈေးကွက်အသုံးပြုသူအားလုံး သင့်အမည်၊ ဖုန်းနံပါတ်၊ ဓာတ်ပုံနှင့် အထက်ပါ တည်နေရာကို မြင်နိုင်ပါသည်။',
                      ),
                    ),
                    if (error != null)
                      Text(
                        error!,
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.error,
                        ),
                      ),
                    const SizedBox(height: 12),
                    if (busy)
                      const LinearProgressIndicator()
                    else
                      FilledButton.icon(
                        onPressed: publish,
                        icon: Icon(
                          editing ? Icons.save_outlined : Icons.publish,
                        ),
                        label: Text(
                          editing
                              ? t('Save changes', 'ပြင်ဆင်ချက် သိမ်းမည်')
                              : t('Publish listing', 'ရောင်းရန် တင်မည်'),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

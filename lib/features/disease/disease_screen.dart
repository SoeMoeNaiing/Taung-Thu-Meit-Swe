import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path/path.dart' as p;

import '../../core/i18n/l10n_ext.dart';
import '../../core/services/ai/disease_detector.dart';
import '../../core/services/ai/disease_providers.dart';
import '../../core/services/ai/detection_outcome.dart';
import '../../core/services/auth/session_provider.dart';
import '../../core/services/disease/ai_logs_repository.dart';
import '../../core/services/disease/scan_history.dart';
import '../../core/services/disease/disease_data_service.dart';
import '../../core/services/disease/disease_detections_repository.dart';
import '../../core/services/location/device_location_service.dart';
import '../../core/services/location/location_resolver.dart';
import '../../core/services/location/location_provider.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/appwrite_file_image.dart';
import '../../core/widgets/product_buy_sheet.dart';

// Scans can complete after navigating back to Farm records.
final _refreshScansProvider = Provider(
  (ref) => ({required bool local}) {
    if (!ref.mounted) return;
    if (local) {
      ref.invalidate(localScansProvider);
    } else {
      ref.invalidate(cloudScansProvider);
    }
  },
);

class DiseaseScreen extends ConsumerStatefulWidget {
  const DiseaseScreen({super.key});
  @override
  ConsumerState<DiseaseScreen> createState() => _DiseaseScreenState();
}

class _DiseaseScreenState extends ConsumerState<DiseaseScreen> {
  final ImagePicker _picker = ImagePicker();
  XFile? _image;
  DiseaseDetection? _result;
  KnowledgeDoc? _knowledge;
  bool _busy = false;
  String? _error;
  bool _locBusy = false;

  List<SuggestedProduct>? _suggestions;
  bool _suggestLoading = false;
  String? _suggestError;
  int _suggestRequest = 0;

  Future<void> _pick(ImageSource source) async {
    final f = await _picker.pickImage(
      source: source,
      maxWidth: 1024,
      imageQuality: 80,
    );
    if (!mounted || f == null || _busy) return;
    setState(() {
      _image = f;
      _result = null;
      _knowledge = null;
      _error = null;
      _suggestions = null;
      _suggestError = null;
      _suggestLoading = false;
      _suggestRequest++;
    });
  }

  Future<void> _detect() async {
    final image = _image;
    if (image == null || _busy) return;
    final userId = ref.read(currentUserIdProvider);
    final history = ref.read(scanHistoryProvider);
    final refresh = ref.read(_refreshScansProvider);
    final logs = ref.read(aiLogsRepositoryProvider);
    final cloud = ref.read(diseaseDetectionsRepositoryProvider);
    final imageName = p.basename(image.path);
    final my = context.isMyanmar;
    setState(() {
      _busy = true;
      _error = null;
      _result = null;
      _knowledge = null;
      _suggestions = null;
      _suggestError = null;
      _suggestLoading = false;
      _suggestRequest++;
    });
    final sw = Stopwatch()..start();
    DetectionOutcome outcome;
    try {
      final detector = await ref.read(diseaseDetectorProvider.future);
      outcome = await detector
          .detect(image.path)
          .timeout(const Duration(seconds: 45));
    } catch (e) {
      outcome = DetectionOutcome.failure(error: e.toString());
    }
    sw.stop();
    unawaited(
      logs.log(
        userId: userId,
        imageName: imageName,
        outcome: outcome,
        durationMs: sw.elapsedMilliseconds,
      ),
    );
    final result = outcome.detection;
    String? message = outcome.error;
    KnowledgeDoc? knowledge;
    if (result != null && !result.isHealthy) {
      knowledge = await ref
          .read(diseaseDataServiceProvider)
          .getOneKnowledgeReference();
    }
    if (result == null &&
        (outcome.httpStatus == 503 ||
            (outcome.error?.contains('503') ?? false))) {
      message = my
          ? 'AI ဝန်ဆောင်မှု ယာယီမရနိုင်ပါ။ ခဏစောင့်ပြီး ဤဓာတ်ပုံဖြင့် ထပ်စမ်းပါ။'
          : 'The AI service is temporarily busy. Wait a moment and retry this photo.';
    }
    if (result != null) {
      try {
        await history.save(userId, result, File(image.path));
        refresh(local: true);
      } catch (_) {
        message = my
            ? 'ဓာတ်ပုံနှင့် ရလဒ်ကို ဖုန်းတွင် မသိမ်းနိုင်ပါ။'
            : 'Could not save this photo and result on your phone.';
      }
      unawaited(
        cloud
            .create(detection: result, userId: userId, imageName: imageName)
            .then<void>((_) {
              refresh(local: false);
            }, onError: (Object _) {}),
      );
    }
    if (!mounted) return;
    setState(() {
      _busy = false;
      _error = message;
      _result = result;
      _knowledge = knowledge;
    });
    if (result != null && !result.isHealthy) {
      unawaited(_loadSuggestions(result, knowledge));
    }
  }

  Future<void> _loadSuggestions(
    DiseaseDetection detection,
    KnowledgeDoc? knowledge,
  ) async {
    final request = ++_suggestRequest;
    setState(() {
      _suggestLoading = true;
      _suggestError = null;
    });
    try {
      final items = await ref
          .read(diseaseDataServiceProvider)
          .suggestProductsForDetection(detection, knowledge: knowledge);
      if (!mounted || request != _suggestRequest) return;
      setState(() {
        _suggestLoading = false;
        _suggestions = items;
      });
    } catch (_) {
      if (!mounted || request != _suggestRequest) return;
      setState(() {
        _suggestLoading = false;
        _suggestError = context.tr(
          'Could not load suggested products.',
          'အကြံပြု ပစ္စည်းများကို မရယူနိုင်ပါ။',
        );
      });
    }
  }

  Future<void> _openBuy(SuggestedProduct suggestion) async {
    final shop = suggestion.shop;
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
      product: suggestion.product,
      shop: shop,
    );
    if (!mounted || placed != true) return;
    final result = _result;
    if (result != null) unawaited(_loadSuggestions(result, _knowledge));
  }

  Future<void> _updateLocation() async {
    setState(() => _locBusy = true);
    try {
      final coords = await ref
          .read(deviceLocationServiceProvider)
          .resolveCurrentPosition();
      if (coords != null) {
        final place = await ref
            .read(locationResolverProvider)
            .resolve(coords.lat, coords.lng);
        await ref
            .read(farmLocationControllerProvider.notifier)
            .useGpsCoordinates(lat: coords.lat, lng: coords.lng, place: place);
      }
    } catch (_) {}
    if (mounted) setState(() => _locBusy = false);
  }

  @override
  Widget build(BuildContext context) {
    final loc = ref.watch(farmLocationControllerProvider).location;
    final colors = context.appColors;
    final result = _result;

    return Scaffold(
      appBar: AppBar(
        title: Text(context.tr('Disease scan', 'ရောဂါစစ်ဆေးခြင်း')),
        actions: [
          IconButton(
            icon: _locBusy
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : Icon(
                    Icons.my_location,
                    color: loc.isGps ? colors.brandPrimary : null,
                  ),
            onPressed: _locBusy ? null : _updateLocation,
            tooltip: loc.isGps
                ? '${loc.lat.toStringAsFixed(3)}, ${loc.lng.toStringAsFixed(3)}'
                : context.tr('Set GPS', 'GPS သတ်မှတ်ရန်'),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
        children: [
          AbsorbPointer(
            absorbing: _busy,
            child: _ImageCard(
              image: _image,
              busy: _busy,
              onGallery: () => _pick(ImageSource.gallery),
              onCamera: () => _pick(ImageSource.camera),
            ),
          ),
          const SizedBox(height: 12),
          FilledButton.icon(
            onPressed: (_image == null || _busy) ? null : _detect,
            icon: _busy
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  )
                : const Icon(Icons.biotech),
            label: Text(
              _busy
                  ? context.tr('Analyzing…', 'ခွဲခြမ်းစိတ်ဖြာနေသည်…')
                  : context.tr('Scan for disease', 'ရောဂါစစ်ဆေးရန်'),
            ),
          ),
          if (_error != null) ...[
            const SizedBox(height: 12),
            _ErrorCard(message: _error!),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: (_busy || _image == null) ? null : _detect,
              icon: const Icon(Icons.refresh),
              label: Text(context.tr('Try again', 'ထပ်စမ်းပါ')),
            ),
          ],
          if (result != null) ...[
            const SizedBox(height: 16),
            if (_error == null)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Row(
                  children: [
                    Icon(
                      Icons.cloud_done_outlined,
                      size: 16,
                      color: colors.brandPrimary,
                    ),
                    const SizedBox(width: 6),
                    Text(
                      context.tr(
                        'Saved to Farm records',
                        'လယ်ယာမှတ်တမ်းတွင် သိမ်းပြီးပါပြီ။',
                      ),
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: colors.brandPrimary,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
            DiseaseResultCard(result: result),
            if (_knowledge != null) ...[
              const SizedBox(height: 12),
              _KnowledgeCard(knowledge: _knowledge!),
            ],
            if (!result.isHealthy) ...[
              const SizedBox(height: 22),
              _SuggestionsSection(
                loading: _suggestLoading,
                error: _suggestError,
                items: _suggestions,
                matched:
                    _suggestions?.isNotEmpty == true &&
                    _suggestions!.first.matched,
                onRetry: () => _loadSuggestions(result, _knowledge),
                onBuy: _openBuy,
              ),
            ],
          ],
        ],
      ),
    );
  }
}

// ─── Supporting widgets ────────────────────────────────────

class _ImageCard extends StatelessWidget {
  const _ImageCard({
    required this.image,
    required this.busy,
    required this.onGallery,
    required this.onCamera,
  });
  final XFile? image;
  final bool busy;
  final VoidCallback onGallery;
  final VoidCallback onCamera;

  @override
  Widget build(BuildContext context) {
    final hasImage = image != null;
    return Card(
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          AspectRatio(
            aspectRatio: 4 / 3,
            child: hasImage
                ? Image.file(
                    File(image!.path),
                    fit: BoxFit.cover,
                    errorBuilder: (_, _, _) => _EmptyImagePlaceholder(),
                  )
                : _EmptyImagePlaceholder(),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
            child: Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: busy ? null : onCamera,
                    icon: const Icon(Icons.camera_alt_outlined, size: 20),
                    label: Text(
                      hasImage
                          ? context.tr('Retake', 'ပြန်ရိုက်')
                          : context.tr('Camera', 'ကင်မရာ'),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: busy ? null : onGallery,
                    icon: const Icon(Icons.photo_library_outlined, size: 20),
                    label: Text(context.tr('Gallery', 'ဓာတ်ပုံ')),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _EmptyImagePlaceholder extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    return Container(
      color: colors.brandTint.withValues(alpha: 0.55),
      alignment: Alignment.center,
      padding: const EdgeInsets.all(20),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 64,
            height: 64,
            decoration: BoxDecoration(
              color: colors.bgSurface,
              shape: BoxShape.circle,
              border: Border.all(color: colors.borderSubtle),
            ),
            child: Icon(
              Icons.add_a_photo_outlined,
              size: 30,
              color: colors.brandPrimary,
            ),
          ),
          const SizedBox(height: 12),
          Text(
            context.tr(
              'Take a clear photo of the affected leaf or stem',
              'ကျရောက်နေသော အရွက် သို့မဟုတ် ပင်စည်ကို ရှင်းလင်းစွာ ရိုက်ပါ',
            ),
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodyMedium
                ?.copyWith(color: colors.textMuted),
          ),
        ],
      ),
    );
  }
}

class _KnowledgeCard extends StatelessWidget {
  const _KnowledgeCard({required this.knowledge});
  final KnowledgeDoc knowledge;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  Icons.menu_book_outlined,
                  size: 20,
                  color: colors.brandPrimary,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    context.tr(
                      'Related disease knowledge',
                      'ဆက်စပ်ရောဂါ အသိပညာ',
                    ),
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
              ],
            ),
            if (knowledge.title.isNotEmpty) ...[
              const SizedBox(height: 8),
              Text(knowledge.title),
            ],
            if (knowledge.treatment case final treatment?) ...[
              const SizedBox(height: 8),
              Text(
                context.tr(
                  'Suggested treatment: $treatment',
                  'အကြံပြုကုသနည်း: $treatment',
                ),
              ),
            ],
            if (knowledge.prevention case final prevention?) ...[
              const SizedBox(height: 8),
              Text(prevention),
            ],
          ],
        ),
      ),
    );
  }
}

class _SuggestionsSection extends StatelessWidget {
  const _SuggestionsSection({
    required this.loading,
    required this.error,
    required this.items,
    required this.matched,
    required this.onRetry,
    required this.onBuy,
  });

  final bool loading;
  final String? error;
  final List<SuggestedProduct>? items;
  final bool matched;
  final VoidCallback onRetry;
  final ValueChanged<SuggestedProduct> onBuy;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final list = items ?? const <SuggestedProduct>[];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Container(
              width: 34,
              height: 34,
              decoration: BoxDecoration(
                color: colors.accentHarvestTint,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(
                Icons.shopping_bag_outlined,
                size: 19,
                color: colors.accentHarvest,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    context.tr('Suggested products', 'အကြံပြုထုတ်ကုန်များ'),
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  Text(
                    matched
                        ? context.tr(
                            'Matched to this diagnosis from real shop stock',
                            'ဤရောဂါနှင့် ကိုက်ညီသော ဆိုင်လက်ကျန်ပစ္စည်းများ',
                          )
                        : context.tr(
                            'In-stock products from real shops',
                            'ဆိုင်များတွင် လက်ကျန်ရှိသော ပစ္စည်းများ',
                          ),
                    style: Theme.of(context).textTheme.bodySmall
                        ?.copyWith(color: colors.textMuted),
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        if (loading)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 24),
            child: Center(child: CircularProgressIndicator()),
          )
        else if (error != null)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    error!,
                    style: Theme.of(context).textTheme.bodyMedium
                        ?.copyWith(color: colors.textMuted),
                  ),
                  const SizedBox(height: 10),
                  OutlinedButton.icon(
                    onPressed: onRetry,
                    icon: const Icon(Icons.refresh),
                    label: Text(context.tr('Retry', 'ထပ်စမ်းပါ')),
                  ),
                ],
              ),
            ),
          )
        else if (list.isEmpty)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Text(
                context.tr(
                  'No matching products are in stock right now. Check back after shops restock.',
                  'ကိုက်ညီသော ပစ္စည်းများ လက်ကျန်မရှိသေးပါ။ ဆိုင်များ ပစ္စည်းပြန်ဖြည့်ပြီးမှ ပြန်ကြည့်ပါ။',
                ),
                style: Theme.of(context).textTheme.bodyMedium
                    ?.copyWith(color: colors.textMuted),
              ),
            ),
          )
        else
          for (final item in list) ...[
            _SuggestedProductCard(
              suggestion: item,
              onBuy: item.shop == null ? null : () => onBuy(item),
            ),
            const SizedBox(height: 10),
          ],
      ],
    );
  }
}

class _SuggestedProductCard extends StatelessWidget {
  const _SuggestedProductCard({required this.suggestion, required this.onBuy});
  final SuggestedProduct suggestion;
  final VoidCallback? onBuy;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final product = suggestion.product;
    final shop = suggestion.shop;
    final orderable = product.isOrderable && shop != null;
    final stock = product.stock;
    final unit = product.unit?.trim() ?? '';
    return Card(
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(14),
              child: SizedBox.square(
                dimension: 92,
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
                    style: Theme.of(context).textTheme.titleSmall,
                  ),
                  if ((product.category ?? '').trim().isNotEmpty) ...[
                    const SizedBox(height: 3),
                    Text(
                      product.category!.trim(),
                      style: Theme.of(context).textTheme.labelSmall?.copyWith(
                        color: colors.brandPrimary,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                  if (shop != null) ...[
                    const SizedBox(height: 3),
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
                            shop.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: Theme.of(context).textTheme.bodySmall
                                ?.copyWith(color: colors.textMuted),
                          ),
                        ),
                      ],
                    ),
                  ],
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              formatMmk(product.price ?? 0),
                              style: Theme.of(context).textTheme.titleSmall
                                  ?.copyWith(
                                    color: colors.accentInfo,
                                    fontWeight: FontWeight.w600,
                                  ),
                            ),
                            Text(
                              stock == null
                                  ? (orderable
                                        ? context.tr('In stock', 'လက်ကျန်ရှိ')
                                        : context.tr(
                                            'Unavailable',
                                            'မရနိုင်ပါ',
                                          ))
                                  : stock <= 0
                                  ? context.tr('Out of stock', 'လက်ကျန်မရှိ')
                                  : context.tr(
                                      '$stock${unit.isEmpty ? '' : ' $unit'} in stock',
                                      'လက်ကျန် $stock${unit.isEmpty ? '' : ' $unit'}',
                                    ),
                              style: Theme.of(context).textTheme.bodySmall
                                  ?.copyWith(
                                    color: orderable
                                        ? colors.textMuted
                                        : Theme.of(context).colorScheme.error,
                                  ),
                            ),
                          ],
                        ),
                      ),
                      FilledButton.icon(
                        onPressed: orderable ? onBuy : null,
                        style: FilledButton.styleFrom(
                          minimumSize: const Size(0, 38),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 8,
                          ),
                        ),
                        icon: const Icon(
                          Icons.shopping_cart_checkout,
                          size: 17,
                        ),
                        label: Text(context.tr('Buy', 'ဝယ်မည်')),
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
  }
}

class _ErrorCard extends StatelessWidget {
  const _ErrorCard({required this.message});
  final String message;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Card(
      color: scheme.errorContainer,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(Icons.error_outline, color: scheme.onErrorContainer),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                message,
                style: TextStyle(color: scheme.onErrorContainer),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class DiseaseResultCard extends StatelessWidget {
  const DiseaseResultCard({super.key, required this.result});
  final DiseaseDetection result;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final colors = context.appColors;
    final healthy = result.isHealthy;
    return Card(
      color: healthy ? scheme.primaryContainer : scheme.errorContainer,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  healthy ? Icons.check_circle : Icons.warning_amber_rounded,
                  color: healthy ? scheme.primary : scheme.error,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    healthy
                        ? context.tr('Healthy plant', 'ကျန်းမာသောအပင်')
                        : context.tr('Disease detected', 'ရောဂါတွေ့ရှိသည်'),
                    style: Theme.of(context).textTheme.titleMedium
                        ?.copyWith(fontWeight: FontWeight.w600),
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: colors.bgSurface.withValues(alpha: 0.72),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    '${(result.confidence * 100).round()}%',
                    style: Theme.of(context).textTheme.labelLarge
                        ?.copyWith(fontWeight: FontWeight.w600),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            if (result.plant.isNotEmpty)
              Text('${context.tr('Crop', 'သီးနှံ')}: ${result.plant}'),
            if (result.disease.isNotEmpty)
              Text('${context.tr('Disease', 'ရောဂါ')}: ${result.disease}'),
            if (result.symptoms.isNotEmpty) ...[
              const SizedBox(height: 8),
              for (final symptom in result.symptoms) Text('• $symptom'),
            ],
            if (result.treatment.isNotEmpty) ...[
              const SizedBox(height: 8),
              Text(result.treatment),
            ],
            if (result.prevention.isNotEmpty) ...[
              const SizedBox(height: 8),
              Text(result.prevention),
            ],
            if (result.medications.isNotEmpty) ...[
              const SizedBox(height: 10),
              for (final m in result.medications)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 3),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Padding(
                        padding: EdgeInsets.only(top: 2),
                        child: Icon(Icons.medication_outlined, size: 17),
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          m.activeIngredient.isEmpty
                              ? m.name
                              : '${m.name} — ${m.activeIngredient}',
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ],
        ),
      ),
    );
  }
}

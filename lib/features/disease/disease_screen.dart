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
import '../../core/services/backend/public_api_models.dart';
import '../../core/services/disease/ai_logs_repository.dart';
import '../../core/services/disease/scan_history.dart';
import '../../core/services/disease/disease_data_service.dart';
import '../../core/services/disease/knowledge_repository.dart';
import '../../core/services/disease/knowledge_search.dart';
import '../../core/services/location/device_location_service.dart';
import '../../core/services/location/location_resolver.dart';
import '../../core/services/location/location_provider.dart';
import '../../core/services/sync/sync_hooks.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/appwrite_file_image.dart';
import '../../core/widgets/farm_ui_kit.dart';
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
  KnowledgeSearchResult? _knowledge;
  List<RagMedicationGuidance> _guidance = const [];
  bool _knowledgeLoading = false;
  int _knowledgeRequest = 0;
  bool _busy = false;
  String? _error;
  bool _locBusy = false;

  List<SuggestedProduct>? _suggestions;
  bool _suggestLoading = false;
  String? _suggestError;
  int _suggestRequest = 0;

  @override
  void initState() {
    super.initState();
    unawaited(_warmKnowledgeCache());
  }

  Future<void> _warmKnowledgeCache() async {
    try {
      await ref.read(knowledgeRepositoryProvider).syncIfNeeded();
    } catch (_) {
      // Offline or backend unavailable; cached knowledge remains searchable.
    }
  }

  void _clearKnowledge() {
    _knowledgeRequest++;
    _knowledge = null;
    _guidance = const [];
    _knowledgeLoading = false;
  }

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
      _clearKnowledge();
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
    final imageName = p.basename(image.path);
    final my = context.isMyanmar;
    setState(() {
      _busy = true;
      _error = null;
      _result = null;
      _clearKnowledge();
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
          .timeout(const Duration(seconds: 180));
    } on TimeoutException {
      outcome = DetectionOutcome.failure(
        error: 'Offline image analysis timed out. Please try again.',
        errorCode: 'timeout',
      );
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
    if (result == null) {
      if (outcome.httpStatus == 503 ||
          (outcome.error?.contains('503') ?? false)) {
        message = my
            ? 'AI ဝန်ဆောင်မှု ယာယီမရနိုင်ပါ။ ခဏစောင့်ပြီး ဤဓာတ်ပုံဖြင့် ထပ်စမ်းပါ။'
            : 'The AI service is temporarily busy. Wait a moment and retry this photo.';
      } else {
        message = _friendlyDetectionError(outcome, my) ?? message;
      }
    }
    if (result != null) {
      try {
        await history.save(userId, result, File(image.path));
        refresh(local: true);
        requestSyncFromWidget(ref, const SyncRequest(scans: true));
      } catch (_) {
        message = my
            ? 'ဓာတ်ပုံနှင့် ရလဒ်ကို ဖုန်းတွင် မသိမ်းနိုင်ပါ။'
            : 'Could not save this photo and result on your phone.';
      }
    }
    if (!mounted) return;
    setState(() {
      _busy = false;
      _error = message;
      _result = result;
    });
    if (result != null && !result.isHealthy) {
      unawaited(_loadKnowledge(result));
    }
  }

  String? _friendlyDetectionError(DetectionOutcome outcome, bool my) {
    switch (outcome.errorCode) {
      case 'modelUnavailable':
        return my
            ? 'အော့ဖ်လိုင်း Gemma မော်ဒယ်ကို မဒေါင်းလုဒ်ရသေးပါ။ အော့ဖ်လိုင်းမော်ဒယ်များကို ဒေါင်းလုဒ်လုပ်ပြီး ထပ်စမ်းပါ။'
            : 'The offline Gemma model is not downloaded. Download the offline AI models and try again.';
      case 'projectorMissing':
        return my
            ? 'အော့ဖ်လိုင်း ရူပါရုံမော်ဒယ်ဖိုင် မပြည့်စုံပါ။ အော့ဖ်လိုင်းမော်ဒယ်များကို ဒေါင်းလုဒ်လုပ်ပြီး ထပ်စမ်းပါ။'
            : 'The offline vision model file is missing. Download the offline AI models and try again.';
      case 'visionUnsupported':
        return my
            ? 'ဤစက်ပစ္စည်းတွင် အော့ဖ်လိုင်း ဓာတ်ပုံစစ်ဆေးမှုကို မပံ့ပိုးပါ။'
            : 'Offline image analysis is not supported on this device runtime.';
      case 'generationFailed':
        return my
            ? 'အော့ဖ်လိုင်း ဓာတ်ပုံစစ်ဆေးမှု မအောင်မြင်ပါ။ ထပ်စမ်းပါ။'
            : 'Offline image analysis failed. Please try again.';
      case 'emptyResponse':
        return my
            ? 'မော်ဒယ်မှ အဖြေမရရှိပါ။ ထပ်စမ်းပါ။'
            : 'The offline model returned no answer. Please try again.';
      case 'invalidJson':
        return my
            ? 'မော်ဒယ်အဖြေကို ဖတ်၍မရပါ။ ထပ်စမ်းပါ။'
            : 'The offline model answer could not be read. Please try again.';
      case 'timeout':
        return my
            ? 'အော့ဖ်လိုင်း ဓာတ်ပုံစစ်ဆေးမှု အချိန်ကြာမြင့်လွန်းပါသည်။ ထပ်စမ်းပါ။'
            : 'Offline image analysis timed out. Please try again.';
      case 'imageInvalid':
        return my
            ? 'ဓာတ်ပုံကို ဖတ်၍မရပါ။ အခြားဓာတ်ပုံဖြင့် ထပ်စမ်းပါ။'
            : 'This photo could not be read. Try another photo.';
      default:
        return null;
    }
  }

  Future<void> _loadKnowledge(DiseaseDetection detection) async {
    final request = ++_knowledgeRequest;
    _suggestRequest++;
    setState(() {
      _knowledgeLoading = true;
      _knowledge = null;
      _guidance = const [];
      _suggestions = null;
      _suggestError = null;
      _suggestLoading = true;
    });
    final repository = ref.read(knowledgeRepositoryProvider);
    final disease = detection.disease.trim().isNotEmpty
        ? detection.disease.trim()
        : detection.plant.trim();
    final crop = detection.plant.trim();
    KnowledgeSearchResult result;
    try {
      result = await repository.search(
        query: disease,
        cropType: crop.isEmpty ? null : crop,
        limit: 4,
      );
      if (result.hits.isEmpty && crop.isNotEmpty && disease.isNotEmpty) {
        result = result.fromCache
            ? repository.cachedSearch(query: disease, limit: 4)
            : await repository.search(query: disease, limit: 4);
      }
    } catch (_) {
      result = repository.cachedSearch(
        query: disease,
        cropType: crop.isEmpty ? null : crop,
        limit: 4,
      );
    }
    if (!mounted || request != _knowledgeRequest) return;
    final guidance = buildRagMedicationGuidance(result.hits);
    setState(() {
      _knowledgeLoading = false;
      _knowledge = result;
      _guidance = guidance;
    });
    unawaited(_loadSuggestions(detection, result.hits));
  }

  Future<void> _loadSuggestions(
    DiseaseDetection detection,
    List<KnowledgeSearchHit> knowledgeHits,
  ) async {
    final request = ++_suggestRequest;
    setState(() {
      _suggestLoading = true;
      _suggestError = null;
    });
    try {
      final items = await ref
          .read(diseaseDataServiceProvider)
          .suggestProductsForDetection(detection, knowledgeHits: knowledgeHits);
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
    if (result != null) {
      unawaited(_loadSuggestions(result, _knowledge?.hits ?? const []));
    }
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
        leading: Navigator.of(context).canPop() ? const FarmBackButton() : null,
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
      body: FarmAmbientBackground(
        child: ListView(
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
                  ? SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Theme.of(context).colorScheme.onPrimary,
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
              if (_knowledgeLoading || _knowledge != null) ...[
                const SizedBox(height: 12),
                KnowledgeEvidenceCard(
                  loading: _knowledgeLoading,
                  result: _knowledge,
                  guidance: _guidance,
                ),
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
                  onRetry: () =>
                      _loadSuggestions(result, _knowledge?.hits ?? const []),
                  onBuy: _openBuy,
                ),
              ],
            ],
          ],
        ),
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
    return FarmGlassSurface(
      padding: EdgeInsets.zero,
      radius: FarmLayout.radiusCard,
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
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
            child: Row(
              children: [
                Expanded(
                  child: FarmActionButton(
                    label: hasImage
                        ? context.tr('Retake', 'ပြန်ရိုက်')
                        : context.tr('Camera', 'ကင်မရာ'),
                    icon: Icons.camera_alt_outlined,
                    variant: FarmButtonVariant.outline,
                    height: 50,
                    labelStyle: const TextStyle(fontSize: 14),
                    onPressed: busy ? null : onCamera,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: FarmActionButton(
                    label: context.tr('Gallery', 'ဓာတ်ပုံ'),
                    icon: Icons.photo_library_outlined,
                    variant: FarmButtonVariant.outline,
                    height: 50,
                    labelStyle: const TextStyle(fontSize: 14),
                    onPressed: busy ? null : onGallery,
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
      color: colors.leafMist50,
      alignment: Alignment.center,
      padding: const EdgeInsets.all(20),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          FarmIconBadge(
            icon: Icons.add_a_photo_outlined,
            size: 64,
            iconSize: 30,
            radius: 20,
            background: colors.bgSurface,
            foreground: colors.brandPrimary,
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

/// Renders grounded knowledge evidence and medication guidance for a scan.
///
/// Citations include the published document title and source; guidance items
/// only come from retrieved excerpts, so offline and online results share the
/// same presentation.
class KnowledgeEvidenceCard extends StatelessWidget {
  const KnowledgeEvidenceCard({
    super.key,
    required this.loading,
    required this.result,
    required this.guidance,
  });

  final bool loading;
  final KnowledgeSearchResult? result;
  final List<RagMedicationGuidance> guidance;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final hits = result?.hits ?? const <KnowledgeSearchHit>[];
    final fromCache = result?.fromCache ?? false;
    return FarmCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          FarmSectionHeader(
            icon: Icons.menu_book_outlined,
            title: context.tr(
              'Knowledge base guidance',
              'အသိပညာစာကြည့်တိုက် အကြံပြုချက်',
            ),
            trailing: fromCache
                ? _KnowledgeBadge(
                    label: context.tr(
                      'Offline library',
                      'အော့ဖ်လိုင်း စာကြည့်တိုက်',
                    ),
                  )
                : null,
          ),
          if (loading) ...[
            const SizedBox(height: 12),
            Row(
              children: [
                const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    context.tr(
                      'Searching published knowledge…',
                      'ထုတ်ဝေထားသော အသိပညာများကို ရှာဖွေနေသည်…',
                    ),
                    style: Theme.of(context).textTheme.bodySmall
                        ?.copyWith(color: colors.textMuted),
                  ),
                ),
              ],
            ),
          ] else if (hits.isEmpty) ...[
            const SizedBox(height: 8),
            Text(
              context.tr(
                'No matching published guidance was found for this result.',
                'ဤရလဒ်အတွက် ကိုက်ညီသော ထုတ်ဝေထားသည့် အကြံပြုချက် မတွေ့ပါ။',
              ),
              style: Theme.of(context).textTheme.bodyMedium
                  ?.copyWith(color: colors.textMuted),
            ),
          ] else ...[
            if (guidance.isNotEmpty) ...[
              const SizedBox(height: 12),
              Text(
                context.tr(
                  'Medication & treatment guidance',
                  'ဆေးဝါးနှင့် ကုသနည်း အကြံပြုချက်',
                ),
                style: Theme.of(context).textTheme.titleSmall
                    ?.copyWith(fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 8),
              for (final item in guidance) _GuidanceTile(item: item),
              const SizedBox(height: 4),
              Text(
                context.tr(
                  'Always follow the product label and local extension advice before applying.',
                  'မသုံးမီ ထုတ်ကုန်အညွှန်းနှင့် ဒေသခံ စိုက်ပျိုးရေးအကြံပေးချက်များကို လိုက်နာပါ။',
                ),
                style: Theme.of(context).textTheme.bodySmall
                    ?.copyWith(color: colors.textMuted),
              ),
            ],
            const SizedBox(height: 12),
            Text(
              context.tr(
                'Sources from the knowledge library',
                'အသိပညာစာကြည့်တိုက်မှ ကိုးကားချက်များ',
              ),
              style: Theme.of(context).textTheme.titleSmall
                  ?.copyWith(fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 8),
            for (final hit in hits.take(3)) _KnowledgeSourceTile(hit: hit),
          ],
        ],
      ),
    );
  }
}

class _KnowledgeBadge extends StatelessWidget {
  const _KnowledgeBadge({required this.label});
  final String label;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: colors.leafMist50,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: colors.brandPrimary.withValues(alpha: 0.25)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.offline_pin_outlined,
            size: 13,
            color: colors.brandPrimary,
          ),
          const SizedBox(width: 4),
          Text(
            label,
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
              color: colors.brandPrimary,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

class _GuidanceTile extends StatelessWidget {
  const _GuidanceTile({required this.item});
  final RagMedicationGuidance item;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final citation = [
      item.sourceTitle,
      if ((item.source ?? '').trim().isNotEmpty) item.source!.trim(),
    ].where((e) => e.isNotEmpty).join(' · ');
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: colors.leafSurfaceAlt,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: colors.borderSubtle),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if ((item.ingredient ?? '').trim().isNotEmpty) ...[
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                color: colors.accentHarvestTint,
                borderRadius: BorderRadius.circular(999),
              ),
              child: Text(
                item.ingredient!.trim(),
                style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  color: colors.accentHarvest,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            const SizedBox(height: 6),
          ],
          Text(item.detail, style: Theme.of(context).textTheme.bodyMedium),
          if (citation.isNotEmpty) ...[
            const SizedBox(height: 6),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  Icons.format_quote_outlined,
                  size: 14,
                  color: colors.textMuted,
                ),
                const SizedBox(width: 4),
                Expanded(
                  child: Text(
                    citation,
                    style: Theme.of(context).textTheme.bodySmall
                        ?.copyWith(color: colors.textMuted),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _KnowledgeSourceTile extends StatelessWidget {
  const _KnowledgeSourceTile({required this.hit});
  final KnowledgeSearchHit hit;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final meta = [hit.document.source, hit.document.author]
        .whereType<String>()
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty)
        .toSet()
        .join(' · ');
    return Container(
      key: ValueKey('knowledge_hit_${hit.document.id}'),
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: colors.bgSurface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: colors.borderSubtle),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(
                Icons.description_outlined,
                size: 16,
                color: colors.brandPrimary,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  hit.document.title.isEmpty
                      ? context.tr('Untitled document', 'ခေါင်းစဉ်မဲ့ စာတမ်း')
                      : hit.document.title,
                  style: Theme.of(context).textTheme.titleSmall
                      ?.copyWith(fontWeight: FontWeight.w600),
                ),
              ),
            ],
          ),
          if (hit.snippet.trim().isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(
              hit.snippet.trim(),
              maxLines: 4,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.bodySmall
                  ?.copyWith(color: colors.textMuted, height: 1.45),
            ),
          ],
          if (meta.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(
              meta,
              style: Theme.of(context).textTheme.labelSmall
                  ?.copyWith(color: colors.textMuted),
            ),
          ],
        ],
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
            FarmIconBadge(
              icon: Icons.shopping_bag_outlined,
              size: 36,
              iconSize: 20,
              radius: 11,
              background: colors.accentHarvestTint,
              foreground: colors.accentHarvest,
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
          FarmCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  error!,
                  style: Theme.of(context).textTheme.bodyMedium
                      ?.copyWith(color: colors.textMuted),
                ),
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
          )
        else if (list.isEmpty)
          FarmCard(
            color: colors.leafSurfaceAlt,
            child: Text(
              context.tr(
                'No matching products are in stock right now. Check back after shops restock.',
                'ကိုက်ညီသော ပစ္စည်းများ လက်ကျန်မရှိသေးပါ။ ဆိုင်များ ပစ္စည်းပြန်ဖြည့်ပြီးမှ ပြန်ကြည့်ပါ။',
              ),
              style: Theme.of(context).textTheme.bodyMedium
                  ?.copyWith(color: colors.textMuted),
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
    return FarmCard(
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
                  FarmInfoRow(
                    icon: Icons.storefront_outlined,
                    text: shop.name,
                    iconSize: 14,
                    gap: 4,
                    textStyle: Theme.of(context).textTheme.bodySmall
                        ?.copyWith(color: colors.textMuted),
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
                                  color: colors.accentHarvest,
                                  fontWeight: FontWeight.w600,
                                ),
                          ),
                          Text(
                            stock == null
                                ? (orderable
                                      ? context.tr('In stock', 'လက်ကျန်ရှိ')
                                      : context.tr('Unavailable', 'မရနိုင်ပါ'))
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
                    const SizedBox(width: 6),
                    FarmActionButton(
                      label: context.tr('Buy', 'ဝယ်မည်'),
                      icon: Icons.shopping_cart_checkout,
                      expand: false,
                      height: 44,
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                      labelStyle: const TextStyle(fontSize: 13.5),
                      onPressed: orderable ? onBuy : null,
                    ),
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

class _ErrorCard extends StatelessWidget {
  const _ErrorCard({required this.message});
  final String message;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return FarmCard(
      color: scheme.errorContainer,
      borderColor: scheme.error.withValues(alpha: 0.3),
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
    );
  }
}

class DiseaseResultCard extends StatelessWidget {
  const DiseaseResultCard({super.key, required this.result});
  final DiseaseDetection result;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final healthy = result.isHealthy;
    return FarmCard(
      color: healthy ? colors.leafMist50 : colors.leafSurfaceAlt,
      borderColor: healthy
          ? colors.brandPrimary.withValues(alpha: 0.3)
          : colors.borderSubtle,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              FarmIconBadge(
                icon: healthy
                    ? Icons.check_circle
                    : Icons.warning_amber_rounded,
                size: 38,
                iconSize: 21,
                radius: 12,
                background: healthy ? colors.brandTint : colors.accentInfoTint,
                foreground: healthy ? colors.brandPrimary : colors.accentInfo,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  healthy
                      ? context.tr('Healthy plant', 'ကျန်းမာသောအပင်')
                      : context.tr('Disease detected', 'ရောဂါတွေ့ရှိသည်'),
                  style: Theme.of(context).textTheme.titleMedium
                      ?.copyWith(fontWeight: FontWeight.w600),
                ),
              ),
              const SizedBox(width: 8),
              FarmPill(
                label: '${(result.confidence * 100).round()}%',
                foreground: colors.brandPrimary,
                background: colors.bgSurface,
                borderColor: colors.borderSubtle,
                labelStyle: Theme.of(context).textTheme.labelLarge?.copyWith(
                  color: colors.brandPrimary,
                  fontWeight: FontWeight.w600,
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
    );
  }
}

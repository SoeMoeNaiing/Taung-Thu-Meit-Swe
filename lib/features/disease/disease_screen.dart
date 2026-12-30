import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path/path.dart' as p;

import '../../core/i18n/l10n_ext.dart';
import '../../core/services/ai/disease_detector.dart';
import '../../core/services/backend/public_api_models.dart';
import '../../core/services/disease/disease_data_service.dart';
import '../../core/services/disease/knowledge_repository.dart';
import '../../core/services/disease/knowledge_search.dart';
import '../../core/services/disease/scan_session_controller.dart';
import '../../core/services/location/device_location_service.dart';
import '../../core/services/location/location_provider.dart';
import '../../core/services/location/location_resolver.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/appwrite_file_image.dart';
import '../../core/widgets/farm_ui_kit.dart';
import '../../core/widgets/product_buy_sheet.dart';
import '../voice/voice_assistant_controller.dart';
import '../voice/widgets/offline_download_resource.dart';
import 'scan_progress_card.dart';

class DiseaseScreen extends ConsumerStatefulWidget {
  const DiseaseScreen({super.key});

  @override
  ConsumerState<DiseaseScreen> createState() => _DiseaseScreenState();
}

class _DiseaseScreenState extends ConsumerState<DiseaseScreen> {
  final ImagePicker _picker = ImagePicker();
  String? _pickedPath;
  String? _pickedName;
  bool _locBusy = false;
  bool _checkingModels = false;
  OfflineModelReadiness? _gateIssue;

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

  Future<void> _pick(ImageSource source) async {
    if (ref.read(scanSessionControllerProvider).isRunning) return;
    final f = await _picker.pickImage(
      source: source,
      maxWidth: 1024,
      imageQuality: 80,
    );
    if (!mounted || f == null) return;
    if (ref.read(scanSessionControllerProvider).isRunning) return;
    ref.read(scanSessionControllerProvider.notifier).reset();
    setState(() {
      _pickedPath = f.path;
      _pickedName = p.basename(f.path);
      _gateIssue = null;
    });
  }

  Future<void> _startScan() async {
    final session = ref.read(scanSessionControllerProvider);
    if (session.isRunning || _checkingModels) return;
    final path = session.imagePath ?? _pickedPath;
    if (path == null || path.isEmpty) return;
    setState(() {
      _checkingModels = true;
      _gateIssue = null;
    });
    final readiness = await checkOfflineModelsReadyOrPrompt(context, ref);
    if (!mounted) return;
    if (readiness != OfflineModelReadiness.ready) {
      setState(() {
        _checkingModels = false;
        _gateIssue = readiness;
      });
      return;
    }
    setState(() => _checkingModels = false);
    if (ref.read(scanSessionControllerProvider).isRunning) return;
    final name = session.imageName ?? _pickedName ?? p.basename(path);
    unawaited(
      ref
          .read(scanSessionControllerProvider.notifier)
          .start(imagePath: path, imageName: name),
    );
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
    unawaited(
      ref.read(scanSessionControllerProvider.notifier).refreshSuggestions(),
    );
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
    final session = ref.watch(scanSessionControllerProvider);
    final voiceState = ref.watch(voiceAssistantControllerProvider);
    ref.listen(voiceAssistantControllerProvider, (previous, next) {
      if (mounted && _gateIssue != null && next.isDownloaded) {
        setState(() => _gateIssue = null);
      }
    });
    final running = session.isRunning;
    final imagePath = session.imagePath ?? _pickedPath;
    final result = session.result;
    final my = context.isMyanmar;

    final gateActive = _gateIssue != null && !voiceState.isDownloaded;
    String? gateMessage;
    if (gateActive) {
      if (voiceState.isDownloading) {
        final total = voiceState.totalModelBytes > 0
            ? voiceState.totalModelBytes
            : voiceState.downloadTotalBytes;
        final downloaded = voiceState.totalModelBytes > 0
            ? voiceState.totalDownloadedBytes
            : voiceState.downloadedBytes;
        final percent = total > 0
            ? ((downloaded / total).clamp(0.0, 1.0) * 100).round()
            : null;
        final suffix = percent != null ? ' ($percent%)' : '';
        gateMessage = context.tr(
          'Offline AI is still downloading$suffix. Wait until it finishes, then scan this photo.',
          'အော့ဖ်လိုင်း AI ကို ဒေါင်းလုဒ်လုပ်နေဆဲဖြစ်သည်$suffix။ ပြီးဆုံးသည်အထိ စောင့်ပြီးမှ ဤဓာတ်ပုံကို ထပ်စစ်ပါ။',
        );
      } else {
        gateMessage = context.tr(
          'Offline AI is not downloaded yet. Download it before scanning this photo.',
          'အော့ဖ်လိုင်း AI ကို မသိမ်းရသေးပါ။ ဤဓာတ်ပုံကို မစစ်ဆေးမီ ဒေါင်းလုဒ်လုပ်ပါ။',
        );
      }
    }

    final failureMessage = session.isFailed
        ? scanErrorMessage(
            my: my,
            code: session.failureCode,
            rawError: session.failureRaw,
            httpStatus: session.failureHttpStatus,
          )
        : null;
    final saveFailedMessage = session.saveFailed
        ? context.tr(
            'Could not save this photo and result on your phone.',
            'ဓာတ်ပုံနှင့် ရလဒ်ကို ဖုန်းတွင် မသိမ်းနိုင်ပါ။',
          )
        : null;
    final suggestionsFailedMessage = session.suggestionsFailed
        ? context.tr(
            'Could not load suggested products.',
            'အကြံပြု ပစ္စည်းများကို မရယူနိုင်ပါ။',
          )
        : null;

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
                    color: loc.isGps ? colors.brandStrong : null,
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
              absorbing: running,
              child: _ImageCard(
                imagePath: imagePath,
                busy: running,
                onGallery: () => _pick(ImageSource.gallery),
                onCamera: () => _pick(ImageSource.camera),
              ),
            ),
            const SizedBox(height: 12),
            FilledButton.icon(
              onPressed: (imagePath == null || running || _checkingModels)
                  ? null
                  : _startScan,
              icon: running
                  ? SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: colors.onBrand,
                      ),
                    )
                  : const Icon(Icons.biotech),
              label: Text(
                running
                    ? context.tr('Analyzing…', 'ခွဲခြမ်းစိတ်ဖြာနေသည်…')
                    : context.tr('Scan for disease', 'ရောဂါစစ်ဆေးရန်'),
              ),
            ),
            if (gateMessage != null) ...[
              const SizedBox(height: 12),
              _ErrorCard(
                key: const Key('disease_model_gate_error'),
                message: gateMessage,
              ),
              const SizedBox(height: 8),
              OutlinedButton.icon(
                key: const Key('disease_model_gate_retry'),
                onPressed: (running || _checkingModels || imagePath == null)
                    ? null
                    : _startScan,
                icon: const Icon(Icons.refresh),
                label: Text(context.tr('Try again', 'ထပ်စမ်းပါ')),
              ),
            ],
            if (running) ...[
              const SizedBox(height: 12),
              ScanProgressCard(
                key: const Key('disease_scan_progress_card'),
                keyPrefix: 'disease_scan_progress',
                state: session,
                showLeaveNote: true,
              ),
            ],
            if (failureMessage != null) ...[
              const SizedBox(height: 12),
              _ErrorCard(message: failureMessage),
              const SizedBox(height: 8),
              OutlinedButton.icon(
                key: const Key('disease_scan_retry_button'),
                onPressed: (running || _checkingModels || imagePath == null)
                    ? null
                    : _startScan,
                icon: const Icon(Icons.refresh),
                label: Text(context.tr('Try again', 'ထပ်စမ်းပါ')),
              ),
            ],
            if (result != null) ...[
              const SizedBox(height: 16),
              if (saveFailedMessage != null) ...[
                _ErrorCard(message: saveFailedMessage),
                const SizedBox(height: 10),
              ] else if (session.savedToRecords)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Row(
                    children: [
                      Icon(
                        Icons.cloud_done_outlined,
                        size: 16,
                        color: colors.brandStrong,
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          context.tr(
                            'Saved to Farm records',
                            'လယ်ယာမှတ်တမ်းတွင် သိမ်းပြီးပါပြီ။',
                          ),
                          style: Theme.of(context).textTheme.bodySmall
                              ?.copyWith(
                                color: colors.brandStrong,
                                fontWeight: FontWeight.w600,
                              ),
                        ),
                      ),
                    ],
                  ),
                ),
              DiseaseResultCard(result: result),
              if (!result.isHealthy) ...[
                if (session.knowledgeLoading || session.knowledge != null) ...[
                  const SizedBox(height: 12),
                  KnowledgeEvidenceCard(
                    loading: session.knowledgeLoading,
                    result: session.knowledge,
                    guidance: session.guidance,
                  ),
                ],
                const SizedBox(height: 22),
                _SuggestionsSection(
                  loading: session.suggestionsBusy,
                  error: suggestionsFailedMessage,
                  items: session.suggestions,
                  matched:
                      session.suggestions?.isNotEmpty == true &&
                      session.suggestions!.first.matched,
                  onRetry: () => ref
                      .read(scanSessionControllerProvider.notifier)
                      .refreshSuggestions(),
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
    required this.imagePath,
    required this.busy,
    required this.onGallery,
    required this.onCamera,
  });
  final String? imagePath;
  final bool busy;
  final VoidCallback onGallery;
  final VoidCallback onCamera;

  @override
  Widget build(BuildContext context) {
    final hasImage = imagePath != null;
    return FarmGlassSurface(
      padding: EdgeInsets.zero,
      radius: FarmLayout.radiusCard,
      child: Column(
        children: [
          AspectRatio(
            aspectRatio: 4 / 3,
            child: hasImage
                ? Image.file(
                    File(imagePath!),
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
            foreground: colors.brandStrong,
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
        border: Border.all(color: colors.brandStrong.withValues(alpha: 0.25)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.offline_pin_outlined, size: 13, color: colors.brandStrong),
          const SizedBox(width: 4),
          Text(
            label,
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
              color: colors.brandStrong,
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
                color: colors.brandStrong,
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
    final thumbPx = (92 * MediaQuery.devicePixelRatioOf(context)).round();
    return FarmCard(
      padding: const EdgeInsets.all(12),
      blur: 0,
      glow: false,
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
                cacheWidth: thumbPx,
                cacheHeight: thumbPx,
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
                      color: colors.brandStrong,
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
  const _ErrorCard({super.key, required this.message});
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
          ? colors.brandStrong.withValues(alpha: 0.3)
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
                foreground: healthy ? colors.brandStrong : colors.accentInfo,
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
                foreground: colors.brandStrong,
                background: colors.bgSurface,
                borderColor: colors.borderSubtle,
                labelStyle: Theme.of(context).textTheme.labelLarge?.copyWith(
                  color: colors.brandStrong,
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

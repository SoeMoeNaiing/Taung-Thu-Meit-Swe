import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path/path.dart' as p;

import '../../core/services/ai/disease_detector.dart';
import '../../core/services/ai/disease_providers.dart';
import '../../core/services/ai/detection_outcome.dart';
import '../../core/services/auth/session_provider.dart';
import '../../core/services/disease/ai_logs_repository.dart';
import '../../core/services/disease/scan_history.dart';
import '../../core/services/disease/disease_data_service.dart';
import '../../core/services/disease/disease_detections_repository.dart';
import '../../core/services/location/device_location_service.dart';
import '../../core/services/location/location_provider.dart';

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
    final my = Localizations.localeOf(context).languageCode == 'my';
    setState(() {
      _busy = true;
      _error = null;
      _result = null;
      _knowledge = null;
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
  }

  Future<void> _updateLocation() async {
    setState(() => _locBusy = true);
    try {
      final coords = await ref
          .read(deviceLocationServiceProvider)
          .resolveCurrentPosition();
      if (coords != null) {
        await ref
            .read(farmLocationControllerProvider.notifier)
            .useGpsCoordinates(lat: coords.lat, lng: coords.lng);
      }
    } catch (_) {}
    if (mounted) setState(() => _locBusy = false);
  }

  @override
  Widget build(BuildContext context) {
    final loc = ref.watch(farmLocationControllerProvider).location;

    return Scaffold(
      appBar: AppBar(
        title: const Text('ရောဂါစစ်ဆေးခြင်း'),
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
                    color: loc.isGps ? Colors.green : null,
                  ),
            onPressed: _locBusy ? null : _updateLocation,
            tooltip: loc.isGps
                ? '${loc.lat.toStringAsFixed(3)}, ${loc.lng.toStringAsFixed(3)}'
                : 'Set GPS',
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          AbsorbPointer(
            absorbing: _busy,
            child: _ImageCard(
              image: _image,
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
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.biotech),
            label: Text(_busy ? 'ခွဲခြမ်းစိတ်ဖြာနေသည်…' : 'ရောဂါစစ်ဆေးရန်'),
          ),
          if (_error != null) ...[
            const SizedBox(height: 12),
            _ErrorCard(message: _error!),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: _busy || _image == null ? null : _detect,
              icon: const Icon(Icons.refresh),
              label: Text(
                Localizations.localeOf(context).languageCode == 'my'
                    ? 'ထပ်စမ်းပါ'
                    : 'Try again',
              ),
            ),
          ],
          if (_result != null) ...[
            const SizedBox(height: 12),
            if (_error == null)
              Text(
                Localizations.localeOf(context).languageCode == 'my'
                    ? 'လယ်ယာမှတ်တမ်းတွင် သိမ်းပြီးပါပြီ။'
                    : 'Saved to Farm records',
              ),
            DiseaseResultCard(result: _result!),
            if (_knowledge != null) ...[
              const SizedBox(height: 12),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        Localizations.localeOf(context).languageCode == 'my'
                            ? 'ဆက်စပ်ရောဂါ အသိပညာ'
                            : 'Related disease knowledge',
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      const SizedBox(height: 6),
                      Text(_knowledge!.title),
                      if (_knowledge!.treatment case final treatment?) ...[
                        const SizedBox(height: 8),
                        Text(
                          Localizations.localeOf(context).languageCode == 'my'
                              ? 'အကြံပြုကုသနည်း: $treatment'
                              : 'Suggested treatment: $treatment',
                        ),
                      ],
                      if (_knowledge!.prevention case final prevention?) ...[
                        const SizedBox(height: 8),
                        Text(prevention),
                      ],
                    ],
                  ),
                ),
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
    required this.onGallery,
    required this.onCamera,
  });
  final XFile? image;
  final VoidCallback onGallery;
  final VoidCallback onCamera;

  @override
  Widget build(BuildContext context) {
    return Card(
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          if (image == null)
            const SizedBox(
              height: 220,
              child: Center(child: Icon(Icons.image_outlined, size: 64)),
            )
          else
            Image.file(
              File(image!.path),
              height: 220,
              width: double.infinity,
              fit: BoxFit.cover,
            ),
          Padding(
            padding: const EdgeInsets.all(8),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: [
                OutlinedButton.icon(
                  onPressed: onGallery,
                  icon: const Icon(Icons.photo_library_outlined),
                  label: const Text('ဓာတ်ပုံ'),
                ),
                OutlinedButton.icon(
                  onPressed: onCamera,
                  icon: const Icon(Icons.camera_alt_outlined),
                  label: const Text('ကင်မရာ'),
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
    final healthy = result.isHealthy;
    return Card(
      color: healthy ? scheme.primaryContainer : scheme.errorContainer,
      child: Padding(
        padding: const EdgeInsets.all(14),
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
                    healthy ? 'ကျန်းမာသောအပင်' : 'ရောဂါတွေ့ရှိသည်',
                    style: Theme.of(context).textTheme.titleMedium
                        ?.copyWith(fontWeight: FontWeight.w700),
                  ),
                ),
                Text(
                  '${(result.confidence * 100).round()}%',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ],
            ),
            const SizedBox(height: 8),
            if (result.plant.isNotEmpty) Text('သီးနှံ: ${result.plant}'),
            if (result.disease.isNotEmpty) Text('ရောဂါ: ${result.disease}'),
            const SizedBox(height: 8),
            for (final symptom in result.symptoms) Text('• $symptom'),
            Text(result.treatment),
            if (result.prevention.isNotEmpty) ...[
              const SizedBox(height: 8),
              Text(result.prevention),
            ],
            if (result.medications.isNotEmpty) ...[
              const SizedBox(height: 8),
              ...result.medications.map(
                (m) => Padding(
                  padding: const EdgeInsets.symmetric(vertical: 3),
                  child: Text('• ${m.name} — ${m.activeIngredient}'),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

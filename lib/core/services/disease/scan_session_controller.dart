import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../ai/detection_outcome.dart';
import '../ai/disease_detector.dart';
import '../ai/disease_providers.dart';
import '../auth/session_provider.dart';
import '../backend/public_api_models.dart';
import '../sync/sync_hooks.dart';
import 'ai_logs_repository.dart';
import 'disease_data_service.dart';
import 'knowledge_repository.dart';
import 'knowledge_search.dart';
import 'scan_history.dart';
import 'scan_record_details.dart';

enum ScanSessionStatus {
  idle,
  analyzing,
  knowledge,
  suggestions,
  completed,
  failed,
}

@immutable
class ScanSessionState {
  const ScanSessionState({
    this.generation = 0,
    this.status = ScanSessionStatus.idle,
    this.imagePath,
    this.imageName,
    this.startedAt,
    this.result,
    this.knowledge,
    this.guidance = const <RagMedicationGuidance>[],
    this.suggestions,
    this.suggestionsBusy = false,
    this.suggestionsFailed = false,
    this.savedToRecords = false,
    this.saveFailed = false,
    this.failureCode,
    this.failureRaw,
    this.failureHttpStatus,
  });

  static const ScanSessionState idle = ScanSessionState();

  final int generation;
  final ScanSessionStatus status;
  final String? imagePath;
  final String? imageName;
  final DateTime? startedAt;
  final DiseaseDetection? result;
  final KnowledgeSearchResult? knowledge;
  final List<RagMedicationGuidance> guidance;
  final List<SuggestedProduct>? suggestions;
  final bool suggestionsBusy;
  final bool suggestionsFailed;
  final bool savedToRecords;
  final bool saveFailed;
  final String? failureCode;
  final String? failureRaw;
  final int? failureHttpStatus;

  bool get isIdle => status == ScanSessionStatus.idle;
  bool get isRunning =>
      status == ScanSessionStatus.analyzing ||
      status == ScanSessionStatus.knowledge ||
      status == ScanSessionStatus.suggestions;
  bool get isAnalyzing => status == ScanSessionStatus.analyzing;
  bool get isCompleted => status == ScanSessionStatus.completed;
  bool get isFailed => status == ScanSessionStatus.failed;
  bool get hasResult => result != null;
  bool get knowledgeLoading => status == ScanSessionStatus.knowledge;

  ScanSessionState copyWith({
    int? generation,
    ScanSessionStatus? status,
    String? imagePath,
    String? imageName,
    DateTime? startedAt,
    DiseaseDetection? result,
    KnowledgeSearchResult? knowledge,
    List<RagMedicationGuidance>? guidance,
    List<SuggestedProduct>? suggestions,
    bool? suggestionsBusy,
    bool? suggestionsFailed,
    bool? savedToRecords,
    bool? saveFailed,
    String? failureCode,
    String? failureRaw,
    int? failureHttpStatus,
    bool clearFailure = false,
    bool clearResult = false,
    bool clearKnowledge = false,
  }) {
    return ScanSessionState(
      generation: generation ?? this.generation,
      status: status ?? this.status,
      imagePath: imagePath ?? this.imagePath,
      imageName: imageName ?? this.imageName,
      startedAt: startedAt ?? this.startedAt,
      result: clearResult ? null : (result ?? this.result),
      knowledge: clearKnowledge ? null : (knowledge ?? this.knowledge),
      guidance: clearKnowledge ? const [] : (guidance ?? this.guidance),
      suggestions: suggestions ?? this.suggestions,
      suggestionsBusy: suggestionsBusy ?? this.suggestionsBusy,
      suggestionsFailed: suggestionsFailed ?? this.suggestionsFailed,
      savedToRecords: savedToRecords ?? this.savedToRecords,
      saveFailed: saveFailed ?? this.saveFailed,
      failureCode: clearFailure ? null : (failureCode ?? this.failureCode),
      failureRaw: clearFailure ? null : (failureRaw ?? this.failureRaw),
      failureHttpStatus: clearFailure
          ? null
          : (failureHttpStatus ?? this.failureHttpStatus),
    );
  }
}

/// Human-readable message for a failed scan. Kept as a pure function so the
/// background controller can stay independent of BuildContext.
String scanErrorMessage({
  required bool my,
  String? code,
  String? rawError,
  int? httpStatus,
}) {
  if (httpStatus == 503 ||
      code == 'busy' ||
      (rawError?.contains('503') ?? false)) {
    return my
        ? 'သီးနှံစစ်ဆေးမှု ယာယီမအားပါ။ ခဏစောင့်ပြီး ဤဓာတ်ပုံဖြင့် ထပ်စမ်းပါ။'
        : 'Crop check is busy right now. Wait a moment and try this photo again.';
  }
  switch (code) {
    case 'modelUnavailable':
    case 'projectorMissing':
      return my
          ? 'အော့ဖ်လိုင်း သီးနှံစစ်ဆေးမှု အသင့်မဖြစ်သေးပါ။ ဆက်တင်များတွင် အော့ဖ်လိုင်း AI ကို ဒေါင်းလုဒ်လုပ်ပြီး ထပ်စမ်းပါ။'
          : 'Offline crop check is not ready yet. Download offline AI in Settings and try again.';
    case 'visionUnsupported':
      return my
          ? 'ဤဖုန်းတွင် အော့ဖ်လိုင်း သီးနှံစစ်ဆေးမှုကို မလုပ်ဆောင်နိုင်ပါ။ အင်တာနက်ရသောအခါ ထပ်စမ်းပါ။'
          : 'This phone cannot run offline crop checks. Try again when you are online.';
    case 'generationFailed':
      return my
          ? 'အော့ဖ်လိုင်း သီးနှံစစ်ဆေးမှု မအောင်မြင်ပါ။ ထပ်စမ်းပါ။'
          : 'Offline crop check failed. Please try again.';
    case 'emptyResponse':
      return my
          ? 'သီးနှံစစ်ဆေးမှုမှ ရလဒ်မရရှိပါ။ ထပ်စမ်းပါ။'
          : 'Crop check did not return a result. Please try again.';
    case 'invalidJson':
      return my
          ? 'သီးနှံစစ်ဆေးမှု ရလဒ်ကို ဖတ်၍မရပါ။ ထပ်စမ်းပါ။'
          : 'Could not read the crop check result. Please try again.';
    case 'timeout':
      return my
          ? 'အော့ဖ်လိုင်း သီးနှံစစ်ဆေးမှု အချိန်ကြာမြင့်လွန်းပါသည်။ ထပ်စမ်းပါ။'
          : 'Offline crop check took too long. Please try again.';
    case 'imageInvalid':
      return my
          ? 'ဓာတ်ပုံကို ဖတ်၍မရပါ။ အခြားဓာတ်ပုံဖြင့် ထပ်စမ်းပါ။'
          : 'This photo could not be read. Try another photo.';
    case 'storageFailed':
      return my
          ? 'ဓာတ်ပုံနှင့် ရလဒ်ကို ဖုန်းတွင် မသိမ်းနိုင်ပါ။'
          : 'Could not save this photo and result on your phone.';
    default:
      return my
          ? 'ဤဓာတ်ပုံကို စစ်ဆေး၍မရပါ။ ထပ်စမ်းပါ။'
          : 'Could not check this photo. Please try again.';
  }
}

/// App-owned folder for background scan photos. Picker files can be evicted,
/// so every session copies its photo here before analysis starts.
final scanSessionDirectoryProvider = FutureProvider<Directory>((ref) async {
  final base = await getTemporaryDirectory();
  final dir = Directory(p.join(base.path, 'crop_scan_sessions'));
  await dir.create(recursive: true);
  return dir;
});

class ScanSessionController extends Notifier<ScanSessionState> {
  int _token = 0;
  int _knowledgeToken = 0;
  int _suggestToken = 0;
  String? _ownedImagePath;

  @override
  ScanSessionState build() {
    ref.onDispose(() {
      final path = _ownedImagePath;
      _ownedImagePath = null;
      if (path != null) unawaited(_safeDelete(path));
    });
    return ScanSessionState.idle;
  }

  Future<void> _safeDelete(String? path) async {
    if (path == null || path.isEmpty) return;
    try {
      final file = File(path);
      if (await file.exists()) await file.delete();
    } catch (_) {
      // Best-effort cleanup only.
    }
  }

  Future<void> _replaceOwnedImage(String? next) async {
    final previous = _ownedImagePath;
    _ownedImagePath = next;
    if (previous != null && previous != next) {
      await _safeDelete(previous);
    }
  }

  /// Starts a background scan for [imagePath]. The scan keeps running if the
  /// user leaves the Disease screen or backgrounds the app while the process
  /// is alive.
  Future<void> start({
    required String imagePath,
    required String imageName,
  }) async {
    if (state.isRunning) return;
    final token = ++_token;
    _knowledgeToken++;
    _suggestToken++;
    final startedAt = DateTime.now();
    state = ScanSessionState(
      generation: token,
      status: ScanSessionStatus.analyzing,
      imagePath: imagePath,
      imageName: imageName,
      startedAt: startedAt,
    );

    var workingPath = imagePath;
    try {
      final dir = await ref.read(scanSessionDirectoryProvider.future);
      await dir.create(recursive: true);
      final safeName = p
          .basename(imagePath)
          .replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '_');
      final dest = p.join(dir.path, '${token}_$safeName');
      final copied = await File(imagePath).copy(dest);
      if (!ref.mounted || token != _token) {
        await _safeDelete(copied.path);
        return;
      }
      await _replaceOwnedImage(copied.path);
      workingPath = copied.path;
      state = state.copyWith(imagePath: workingPath);
    } catch (_) {
      // If copying fails we still try the original file; detection will
      // report a friendly image error if it is unreadable.
    }

    if (!ref.mounted || token != _token) return;

    final userId = ref.read(currentUserIdProvider);
    final logs = ref.read(aiLogsRepositoryProvider);
    final sw = Stopwatch()..start();
    DetectionOutcome outcome;
    try {
      final detector = await ref.read(diseaseDetectorProvider.future);
      if (!ref.mounted || token != _token) return;
      outcome = await detector
          .detect(workingPath)
          .timeout(const Duration(minutes: 10));
    } on TimeoutException {
      outcome = DetectionOutcome.failure(
        error: 'Offline crop check took too long. Please try again.',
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
    if (!ref.mounted || token != _token) return;

    final result = outcome.detection;
    if (result == null) {
      final busy =
          outcome.httpStatus == 503 ||
          (outcome.error?.contains('503') ?? false);
      state = ScanSessionState(
        generation: token,
        status: ScanSessionStatus.failed,
        imagePath: state.imagePath,
        imageName: imageName,
        startedAt: startedAt,
        failureCode: busy ? 'busy' : outcome.errorCode,
        failureRaw: outcome.error,
        failureHttpStatus: outcome.httpStatus,
      );
      return;
    }

    if (result.isHealthy) {
      final saved = await _saveScanRecord(
        result: result,
        photoPath: workingPath,
      );
      if (!ref.mounted || token != _token) return;
      state = state.copyWith(
        status: ScanSessionStatus.completed,
        result: result,
        savedToRecords: saved.saved,
        saveFailed: saved.failed,
        suggestionsBusy: false,
        clearFailure: true,
        clearKnowledge: true,
      );
      return;
    }

    state = state.copyWith(
      status: ScanSessionStatus.knowledge,
      result: result,
      suggestionsBusy: true,
      suggestionsFailed: false,
      clearFailure: true,
      clearKnowledge: true,
    );
    await _loadKnowledgeAndSuggestions(token, result, workingPath);
  }

  Future<({bool saved, bool failed})> _saveScanRecord({
    required DiseaseDetection result,
    String? photoPath,
    ScanRecordDetails? details,
  }) async {
    var saved = false;
    var failed = false;
    try {
      final path = photoPath ?? state.imagePath;
      if (path == null || path.isEmpty) {
        throw const FileSystemException('Missing scan photo');
      }
      await ref
          .read(scanHistoryProvider)
          .save(ref.read(currentUserIdProvider), result, File(path), details);
      saved = true;
      if (ref.mounted) {
        ref.invalidate(localScansProvider);
        try {
          ref.read(syncHooksProvider).request(const SyncRequest(scans: true));
        } catch (_) {}
      }
    } catch (_) {
      failed = true;
    }
    return (saved: saved, failed: failed);
  }

  Future<void> _loadKnowledgeAndSuggestions(
    int token,
    DiseaseDetection detection,
    String photoPath,
  ) async {
    final knowledgeToken = ++_knowledgeToken;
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
      result = _cachedKnowledgeOrEmpty(
        repository,
        query: disease,
        cropType: crop.isEmpty ? null : crop,
        limit: 4,
      );
    }
    if (!ref.mounted || token != _token || knowledgeToken != _knowledgeToken) {
      return;
    }
    final guidance = buildRagMedicationGuidance(result.hits);
    state = state.copyWith(
      status: ScanSessionStatus.suggestions,
      knowledge: result,
      guidance: guidance,
    );
    await _loadSuggestions(
      token,
      detection,
      result.hits,
      knowledge: result,
      guidance: guidance,
      photoPath: photoPath,
      persistScan: true,
    );
  }

  KnowledgeSearchResult _cachedKnowledgeOrEmpty(
    KnowledgeRepository repository, {
    required String query,
    String? cropType,
    required int limit,
  }) {
    try {
      return repository.cachedSearch(
        query: query,
        cropType: cropType,
        limit: limit,
      );
    } catch (_) {
      return KnowledgeSearchResult(
        query: query,
        hits: const <KnowledgeSearchHit>[],
        fromCache: true,
      );
    }
  }

  Future<void> _loadSuggestions(
    int token,
    DiseaseDetection detection,
    List<KnowledgeSearchHit> hits, {
    KnowledgeSearchResult? knowledge,
    List<RagMedicationGuidance> guidance = const <RagMedicationGuidance>[],
    String? photoPath,
    bool persistScan = false,
  }) async {
    final suggestToken = ++_suggestToken;
    List<SuggestedProduct>? items;
    var failed = false;
    try {
      items = await ref
          .read(diseaseDataServiceProvider)
          .suggestProductsForDetection(detection, knowledgeHits: hits);
    } catch (_) {
      failed = true;
    }
    if (!ref.mounted || token != _token || suggestToken != _suggestToken) {
      return;
    }
    if (persistScan) {
      final saved = await _saveScanRecord(
        result: detection,
        photoPath: photoPath,
        details: ScanRecordDetails(
          knowledge: knowledge,
          guidance: guidance,
          suggestions: failed ? null : items,
        ),
      );
      if (!ref.mounted || token != _token || suggestToken != _suggestToken) {
        return;
      }
      state = state.copyWith(
        status: ScanSessionStatus.completed,
        suggestions: failed ? null : items,
        suggestionsBusy: false,
        suggestionsFailed: failed,
        savedToRecords: saved.saved,
        saveFailed: saved.failed,
      );
      return;
    }
    state = state.copyWith(
      status: ScanSessionStatus.completed,
      suggestions: failed ? null : items,
      suggestionsBusy: false,
      suggestionsFailed: failed,
    );
    if (!failed && state.savedToRecords) {
      try {
        final updated = await ref
            .read(scanHistoryProvider)
            .updateDetails(
              ref.read(currentUserIdProvider),
              detection.createdAt,
              ScanRecordDetails(
                knowledge: knowledge,
                guidance: guidance,
                suggestions: items,
              ),
            );
        if (updated && ref.mounted) {
          ref.invalidate(localScansProvider);
          try {
            ref.read(syncHooksProvider).request(const SyncRequest(scans: true));
          } catch (_) {}
        }
      } catch (_) {
        // The scan result stays visible even if refreshing its saved copy fails.
      }
    }
  }

  /// Re-queries product suggestions for the current completed scan (used after
  /// a retry tap or a placed order) without restarting the scan pipeline.
  Future<void> refreshSuggestions() async {
    final current = state;
    final detection = current.result;
    if (detection == null || detection.isHealthy) return;
    final token = current.generation;
    _suggestToken++;
    state = state.copyWith(suggestionsBusy: true, suggestionsFailed: false);
    await _loadSuggestions(
      token,
      detection,
      current.knowledge?.hits ?? const [],
      knowledge: current.knowledge,
      guidance: current.guidance,
    );
  }

  /// Clears the session and deletes its owned copy of the photo.
  void reset() {
    _token++;
    _knowledgeToken++;
    _suggestToken++;
    final owned = _ownedImagePath;
    _ownedImagePath = null;
    if (owned != null) unawaited(_safeDelete(owned));
    state = ScanSessionState.idle;
  }
}

final scanSessionControllerProvider =
    NotifierProvider<ScanSessionController, ScanSessionState>(
      ScanSessionController.new,
    );

/// Short in-app notification copy shown when a background scan finishes.
String scanCompletionMessage(ScanSessionState state, {required bool my}) {
  if (state.isFailed) {
    return my
        ? 'သီးနှံစစ်ဆေးမှု မပြီးဆုံးပါ — ပြန်စမ်းကြည့်ပါ'
        : 'Crop check could not finish — tap to try again';
  }
  final result = state.result;
  if (result == null) {
    return my ? 'သီးနှံစစ်ဆေးမှု ပြီးဆုံးပါပြီ' : 'Crop check complete';
  }
  if (result.isHealthy) {
    return my
        ? 'သီးနှံစစ်ဆေးမှု ပြီးဆုံးပါပြီ — အပင်ကျန်းမာနေပါသည်'
        : 'Crop check complete — healthy plant';
  }
  final label = result.disease.trim().isNotEmpty
      ? result.disease.trim()
      : result.plant.trim();
  if (label.isEmpty) {
    return my
        ? 'သီးနှံစစ်ဆေးမှု ပြီးဆုံးပါပြီ — ရလဒ်ကို ကြည့်ပါ'
        : 'Crop check complete — view result';
  }
  return my
      ? 'သီးနှံစစ်ဆေးမှု ပြီးဆုံးပါပြီ — $label'
      : 'Crop check complete — $label';
}

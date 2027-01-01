import 'dart:async';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taung_thu_meit_swe/core/services/ai/detection_outcome.dart';
import 'package:taung_thu_meit_swe/core/services/ai/disease_detector.dart';
import 'package:taung_thu_meit_swe/core/services/ai/disease_providers.dart';
import 'package:taung_thu_meit_swe/core/services/auth/session_provider.dart';
import 'package:taung_thu_meit_swe/core/services/backend/public_api_models.dart';
import 'package:taung_thu_meit_swe/core/services/disease/ai_logs_repository.dart';
import 'package:taung_thu_meit_swe/core/services/disease/disease_data_service.dart';
import 'package:taung_thu_meit_swe/core/services/disease/knowledge_repository.dart';
import 'package:taung_thu_meit_swe/core/services/disease/scan_history.dart';
import 'package:taung_thu_meit_swe/core/services/disease/scan_record_details.dart';
import 'package:taung_thu_meit_swe/core/services/disease/scan_session_controller.dart';
import 'package:taung_thu_meit_swe/core/services/sync/sync_hooks.dart';

typedef _SearchHandler = Future<KnowledgeSearchResult> Function(
  String query,
  String? cropType,
  int limit,
);

typedef _CachedSearchHandler = KnowledgeSearchResult Function(
  String query,
  String? cropType,
  int limit,
);

class _FixedUserIdNotifier extends CurrentUserIdNotifier {
  _FixedUserIdNotifier(this._id);
  final String _id;

  @override
  String build() => _id;
}

class _FakeDetector implements DiseaseDetector {
  _FakeDetector(this.handler);

  Future<DetectionOutcome> Function(String imagePath) handler;
  final List<String> calls = [];

  @override
  Future<DetectionOutcome> detect(String imagePath) {
    calls.add(imagePath);
    return handler(imagePath);
  }
}

class _FakeKnowledgeRepository implements KnowledgeRepository {
  _FakeKnowledgeRepository({this.searchHandler, this.cachedHandler});

  _SearchHandler? searchHandler;
  _CachedSearchHandler? cachedHandler;
  final List<({String query, String? cropType, int limit})> searches = [];
  final List<({String query, String? cropType, int limit})> cachedSearches = [];
  int syncCalls = 0;

  @override
  Future<KnowledgeSyncResult> syncIfNeeded({bool force = false}) async {
    syncCalls++;
    return const KnowledgeSyncResult(
      version: 0,
      documentCount: 0,
      updated: false,
      offline: true,
    );
  }

  @override
  Future<KnowledgeSearchResult> search({
    String query = '',
    String? cropType,
    String? category,
    int limit = 5,
    Duration timeout = const Duration(seconds: 15),
  }) {
    searches.add((query: query, cropType: cropType, limit: limit));
    final handler = searchHandler;
    if (handler == null) {
      return Future.value(
        KnowledgeSearchResult(query: query, hits: const [], fromCache: true),
      );
    }
    return handler(query, cropType, limit);
  }

  @override
  KnowledgeSearchResult cachedSearch({
    String query = '',
    String? cropType,
    String? category,
    int limit = 5,
  }) {
    cachedSearches.add((query: query, cropType: cropType, limit: limit));
    final handler = cachedHandler;
    if (handler == null) {
      return KnowledgeSearchResult(
        query: query,
        hits: const [],
        fromCache: true,
      );
    }
    return handler(query, cropType, limit);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeDiseaseDataService implements DiseaseDataService {
  List<SuggestedProduct> result = const [];
  bool fail = false;
  int calls = 0;
  final List<List<KnowledgeSearchHit>> receivedHits = [];

  @override
  Future<List<SuggestedProduct>> suggestProductsForDetection(
    DiseaseDetection detection, {
    KnowledgeDoc? knowledge,
    List<KnowledgeSearchHit> knowledgeHits = const [],
  }) async {
    calls++;
    receivedHits.add(knowledgeHits);
    if (fail) throw StateError('shop backend offline');
    return result;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _RecordingAiLogs implements AiLogsRepository {
  final List<
    ({
      String userId,
      String imageName,
      DetectionOutcome outcome,
      int durationMs,
    })
  >
  entries = [];

  @override
  Future<void> log({
    required String userId,
    required String imageName,
    required DetectionOutcome outcome,
    required int durationMs,
  }) async {
    entries.add((
      userId: userId,
      imageName: imageName,
      outcome: outcome,
      durationMs: durationMs,
    ));
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _ThrowingScanHistory extends ScanHistory {
  @override
  Future<ScanSyncMetadata> save(
    String userId,
    DiseaseDetection result,
    File source, [
    ScanRecordDetails? details,
  ]) async {
    throw const FileSystemException('disk full');
  }
}

class _Harness {
  _Harness({
    required this.root,
    required this.sourceImage,
    required this.container,
    required this.detector,
    required this.knowledge,
    required this.dataService,
    required this.logs,
    required this.history,
    required this.hooks,
    required this.requests,
    required this.transitions,
  });

  final Directory root;
  final File sourceImage;
  final ProviderContainer container;
  final _FakeDetector detector;
  final _FakeKnowledgeRepository knowledge;
  final _FakeDiseaseDataService dataService;
  final _RecordingAiLogs logs;
  final ScanHistory history;
  final SyncHooks hooks;
  final List<SyncRequest> requests;
  final List<ScanSessionState> transitions;

  ScanSessionController get controller =>
      container.read(scanSessionControllerProvider.notifier);
  ScanSessionState get state => container.read(scanSessionControllerProvider);
  Directory get sessionDir => Directory('${root.path}/sessions');
}

Future<_Harness> _createHarness({
  Future<DetectionOutcome> Function(String imagePath)? detect,
  _FakeKnowledgeRepository? knowledge,
  _FakeDiseaseDataService? dataService,
  ScanHistory? history,
}) async {
  final root = await Directory.systemTemp.createTemp('scan_session_test_');
  addTearDown(() async {
    if (await root.exists()) await root.delete(recursive: true);
  });
  final source = await File('${root.path}/picked.jpg')
      .writeAsBytes([1, 2, 3, 4]);
  final detector = _FakeDetector(
    detect ??
        (_) async => DetectionOutcome.success(detection: _diseasedDetection()),
  );
  final knowledgeRepo = knowledge ?? _FakeKnowledgeRepository();
  final service = dataService ?? _FakeDiseaseDataService();
  final logs = _RecordingAiLogs();
  final hooks = SyncHooks();
  final requests = <SyncRequest>[];
  hooks.attach(requests.add);
  final transitions = <ScanSessionState>[];
  final scanHistory =
      history ?? ScanHistory(root: Directory('${root.path}/history'));
  final container = ProviderContainer(
    overrides: [
      scanSessionDirectoryProvider.overrideWith(
        (ref) async => Directory('${root.path}/sessions'),
      ),
      diseaseDetectorProvider.overrideWith((ref) async => detector),
      knowledgeRepositoryProvider.overrideWithValue(knowledgeRepo),
      diseaseDataServiceProvider.overrideWithValue(service),
      scanHistoryProvider.overrideWithValue(scanHistory),
      aiLogsRepositoryProvider.overrideWithValue(logs),
      currentUserIdProvider.overrideWith(
        () => _FixedUserIdNotifier('farmer-1'),
      ),
      syncHooksProvider.overrideWithValue(hooks),
    ],
  );
  addTearDown(container.dispose);
  container.listen<ScanSessionState>(scanSessionControllerProvider, (_, next) {
    transitions.add(next);
  });
  // Ensure the notifier is built before returning.
  container.read(scanSessionControllerProvider);
  return _Harness(
    root: root,
    sourceImage: source,
    container: container,
    detector: detector,
    knowledge: knowledgeRepo,
    dataService: service,
    logs: logs,
    history: scanHistory,
    hooks: hooks,
    requests: requests,
    transitions: transitions,
  );
}

DiseaseDetection _diseasedDetection({
  String plant = 'Rice',
  String disease = 'Rice blast',
  String rawResponse = '',
}) {
  return DiseaseDetection(
    plant: plant,
    isHealthy: false,
    disease: disease,
    confidence: 0.92,
    symptoms: const ['Leaf spots'],
    treatment: 'Apply recommended fungicide',
    prevention: 'Use resistant varieties',
    medications: const [
      MedicationSuggestion(
        name: 'Fungicide',
        activeIngredient: 'Mancozeb',
        dosage: '2 g/L',
      ),
    ],
    model: 'test-model',
    rawResponse: rawResponse,
    createdAt: DateTime.utc(2026, 12, 28, 1),
  );
}

DiseaseDetection _healthyDetection() {
  return DiseaseDetection(
    plant: 'Rice',
    isHealthy: true,
    disease: '',
    confidence: 0.88,
    symptoms: const [],
    treatment: '',
    prevention: 'Keep monitoring',
    medications: const [],
    model: 'test-model',
    rawResponse: '',
    createdAt: DateTime.utc(2026, 12, 28, 2),
  );
}

const String _cleanChunkText =
    'စပါးဂုတ်ကျိုးရောဂါအတွက် မန်ကိုဇက် မှိုသတ်ဆေးကို ဖျန်းပါ။';

KnowledgeSearchHit _knowledgeHit({String id = 'c1'}) {
  return KnowledgeSearchHit(
    document: const KnowledgeDocumentInfo(
      id: 'doc_rice',
      title: 'စပါးဂုတ်ကျိုးရောဂါ',
      category: 'disease',
      cropType: 'စပါး',
      language: 'my',
      source: 'Department of Agriculture',
      version: 1,
      processingRunId: 'run-1',
    ),
    chunk: KnowledgeChunk(
      id: id,
      documentId: 'doc_rice',
      position: 0,
      text: _cleanChunkText,
      embedding: const [],
      documentVersion: 1,
      runId: 'run-1',
    ),
    score: 0.91,
    snippet: _cleanChunkText,
    matchedTerms: const ['မှိုသတ်ဆေး'],
  );
}

SuggestedProduct _suggestion() {
  final shop = Shop(
    id: 'shop-1',
    name: 'Taungoo Agro',
    township: 'Taungoo',
    lat: 18.94,
    lng: 96.43,
    status: 'verified',
  );
  final product = Product(
    id: 'product-1',
    name: 'Fungicide Plus',
    category: 'မှိုသတ်ဆေး',
    price: 12000,
    stock: 4,
    unit: 'bottle',
    shopId: 'shop-1',
    available: true,
  );
  return SuggestedProduct(product: product, shop: shop, matched: true);
}

Future<void> _waitFor(
  bool Function() predicate, {
  String reason = 'condition',
  Duration timeout = const Duration(seconds: 5),
}) async {
  final deadline = DateTime.now().add(timeout);
  while (!predicate()) {
    if (DateTime.now().isAfter(deadline)) {
      fail('Timed out waiting for $reason');
    }
    await Future<void>.delayed(const Duration(milliseconds: 5));
  }
}

Future<void> _waitForFileGone(String path) async {
  final file = File(path);
  final deadline = DateTime.now().add(const Duration(seconds: 5));
  while (await file.exists()) {
    if (DateTime.now().isAfter(deadline)) {
      fail('Expected $path to be deleted');
    }
    await Future<void>.delayed(const Duration(milliseconds: 5));
  }
}

List<ScanSessionStatus> _compressedStatuses(List<ScanSessionState> states) {
  final statuses = <ScanSessionStatus>[];
  for (final state in states) {
    if (statuses.isEmpty || statuses.last != state.status) {
      statuses.add(state.status);
    }
  }
  return statuses;
}

void main() {
  test(
    'background scan follows staged order and wires all side effects',
    () async {
      final hit = _knowledgeHit();
      final suggestion = _suggestion();
      final dataService = _FakeDiseaseDataService()..result = [suggestion];
      final knowledge = _FakeKnowledgeRepository(
        searchHandler: (query, cropType, limit) async => KnowledgeSearchResult(
          query: query,
          hits: [hit],
          version: 4,
          fromCache: false,
        ),
      );
      late _Harness h;
      const rawAiResponse = '{"plant":"Rice","disease":"Rice blast"}';
      final detection = _diseasedDetection(rawResponse: rawAiResponse);
      h = await _createHarness(
        knowledge: knowledge,
        dataService: dataService,
        detect: (path) async => DetectionOutcome.success(detection: detection),
      );

      await h.controller.start(
        imagePath: h.sourceImage.path,
        imageName: 'picked.jpg',
      );

      expect(_compressedStatuses(h.transitions), [
        ScanSessionStatus.analyzing,
        ScanSessionStatus.knowledge,
        ScanSessionStatus.suggestions,
        ScanSessionStatus.completed,
      ]);

      // Every intermediate state carries the right payload for its stage.
      final knowledgeState = h.transitions.firstWhere(
        (s) => s.status == ScanSessionStatus.knowledge,
      );
      expect(knowledgeState.result, same(detection));
      expect(knowledgeState.savedToRecords, isFalse);
      expect(knowledgeState.suggestionsBusy, isTrue);
      expect(knowledgeState.knowledge, isNull);

      final suggestionsState = h.transitions.firstWhere(
        (s) => s.status == ScanSessionStatus.suggestions,
      );
      expect(suggestionsState.knowledge?.hits, [hit]);
      expect(suggestionsState.guidance, isNotEmpty);
      expect(suggestionsState.guidance.first.ingredient, 'မန်ကိုဇက်');
      expect(suggestionsState.suggestionsBusy, isTrue);

      // The session copies the photo into its own folder and analyzes the copy.
      final finalState = h.state;
      expect(finalState.status, ScanSessionStatus.completed);
      expect(finalState.isCompleted, isTrue);
      expect(finalState.isRunning, isFalse);
      expect(finalState.imageName, 'picked.jpg');
      final ownedPath = finalState.imagePath!;
      expect(ownedPath, isNot(h.sourceImage.path));
      expect(ownedPath, startsWith(h.sessionDir.path));
      expect(await File(ownedPath).exists(), isTrue);
      expect(await File(ownedPath).readAsBytes(), [1, 2, 3, 4]);
      expect(await h.sourceImage.exists(), isTrue);
      expect(h.detector.calls, [ownedPath]);

      expect(finalState.result, same(detection));
      expect(finalState.savedToRecords, isTrue);
      expect(finalState.saveFailed, isFalse);
      expect(finalState.knowledge?.hits, [hit]);
      expect(finalState.knowledge?.fromCache, isFalse);
      expect(finalState.guidance, isNotEmpty);
      expect(finalState.suggestions, [suggestion]);
      expect(finalState.suggestionsBusy, isFalse);
      expect(finalState.suggestionsFailed, isFalse);
      expect(finalState.failureCode, isNull);

      expect(knowledge.searches, hasLength(1));
      expect(knowledge.searches.single.query, 'Rice blast');
      expect(knowledge.searches.single.cropType, 'Rice');
      expect(knowledge.searches.single.limit, 4);
      expect(dataService.calls, 1);
      expect(dataService.receivedHits.single, [hit]);

      // Result, raw AI response, knowledge, guidance and product snapshot land
      // in the local scan history once the pipeline settles.
      final saved = await h.history.read('farmer-1');
      expect(saved, hasLength(1));
      expect(saved.single.result.disease, 'Rice blast');
      expect(saved.single.result.rawResponse, rawAiResponse);
      expect(saved.single.photo, isNotNull);
      expect(await saved.single.photo!.readAsBytes(), [1, 2, 3, 4]);
      final savedDetails = saved.single.details;
      expect(savedDetails, isNotNull);
      expect(savedDetails!.knowledge?.query, 'Rice blast');
      expect(savedDetails.knowledge?.hits.single.chunk.id, 'c1');
      expect(savedDetails.knowledge?.fromCache, isFalse);
      expect(savedDetails.guidance.single.ingredient, 'မန်ကိုဇက်');
      expect(savedDetails.suggestions, hasLength(1));
      final savedSuggestion = savedDetails.suggestions!.single;
      expect(savedSuggestion.product.name, 'Fungicide Plus');
      expect(savedSuggestion.product.price, 12000);
      expect(savedSuggestion.shop?.name, 'Taungoo Agro');
      expect(savedSuggestion.matched, isTrue);

      // AI diagnostics log and scan sync request fire after a saved result.
      expect(h.logs.entries, hasLength(1));
      final log = h.logs.entries.single;
      expect(log.userId, 'farmer-1');
      expect(log.imageName, 'picked.jpg');
      expect(log.outcome.success, isTrue);
      expect(log.outcome.detection, same(detection));
      expect(log.durationMs, greaterThanOrEqualTo(0));

      expect(h.requests, hasLength(1));
      expect(h.requests.single.scans, isTrue);
      expect(h.requests.single.observations, isFalse);
    },
  );

  test('healthy result skips knowledge and product lookups', () async {
    final dataService = _FakeDiseaseDataService()..result = [_suggestion()];
    final knowledge = _FakeKnowledgeRepository(
      searchHandler: (query, cropType, limit) async =>
          KnowledgeSearchResult(query: query, hits: [_knowledgeHit()]),
    );
    final h = await _createHarness(
      knowledge: knowledge,
      dataService: dataService,
      detect: (_) async =>
          DetectionOutcome.success(detection: _healthyDetection()),
    );

    await h.controller.start(
      imagePath: h.sourceImage.path,
      imageName: 'picked.jpg',
    );

    expect(_compressedStatuses(h.transitions), [
      ScanSessionStatus.analyzing,
      ScanSessionStatus.completed,
    ]);
    final state = h.state;
    expect(state.status, ScanSessionStatus.completed);
    expect(state.result?.isHealthy, isTrue);
    expect(state.savedToRecords, isTrue);
    expect(state.saveFailed, isFalse);
    expect(state.knowledge, isNull);
    expect(state.guidance, isEmpty);
    expect(state.suggestions, isNull);
    expect(state.suggestionsBusy, isFalse);
    expect(state.knowledgeLoading, isFalse);
    expect(knowledge.searches, isEmpty);
    expect(knowledge.cachedSearches, isEmpty);
    expect(dataService.calls, 0);
    expect(h.requests.single.scans, isTrue);

    // Re-querying suggestions for a healthy plant is a no-op.
    await h.controller.refreshSuggestions();
    expect(dataService.calls, 0);
    expect(h.state.status, ScanSessionStatus.completed);
  });

  test(
    'new scan replaces owned photo; reset deletes it and clears state',
    () async {
      final h = await _createHarness(
        detect: (_) async =>
            DetectionOutcome.success(detection: _healthyDetection()),
      );

      await h.controller.start(
        imagePath: h.sourceImage.path,
        imageName: 'picked.jpg',
      );
      final firstOwned = h.state.imagePath!;
      expect(await File(firstOwned).exists(), isTrue);

      await h.controller.start(
        imagePath: h.sourceImage.path,
        imageName: 'picked.jpg',
      );
      final secondOwned = h.state.imagePath!;
      expect(secondOwned, isNot(firstOwned));
      expect(await File(secondOwned).exists(), isTrue);
      await _waitForFileGone(firstOwned);

      h.controller.reset();
      final idle = h.state;
      expect(idle.status, ScanSessionStatus.idle);
      expect(idle.isIdle, isTrue);
      expect(idle.imagePath, isNull);
      expect(idle.result, isNull);
      expect(idle.savedToRecords, isFalse);
      await _waitForFileGone(secondOwned);
      expect(await h.sourceImage.exists(), isTrue);
    },
  );

  test('provider disposal deletes the owned photo copy', () async {
    final h = await _createHarness(
      detect: (_) async =>
          DetectionOutcome.success(detection: _healthyDetection()),
    );
    await h.controller.start(
      imagePath: h.sourceImage.path,
      imageName: 'picked.jpg',
    );
    final owned = h.state.imagePath!;
    expect(await File(owned).exists(), isTrue);

    h.container.dispose();
    await _waitForFileGone(owned);
  });

  test('start is ignored while another scan is still running', () async {
    final gate = Completer<DetectionOutcome>();
    final h = await _createHarness(detect: (_) => gate.future);

    final first = h.controller.start(
      imagePath: h.sourceImage.path,
      imageName: 'first.jpg',
    );
    await _waitFor(() => h.detector.calls.isNotEmpty, reason: 'detector call');
    expect(h.state.isRunning, isTrue);
    expect(h.state.imageName, 'first.jpg');

    await h.controller.start(
      imagePath: h.sourceImage.path,
      imageName: 'second.jpg',
    );
    expect(h.state.imageName, 'first.jpg');
    expect(h.detector.calls, hasLength(1));

    gate.complete(DetectionOutcome.success(detection: _healthyDetection()));
    await first;
    expect(h.state.status, ScanSessionStatus.completed);
    expect(h.state.imageName, 'first.jpg');
    expect(h.detector.calls, hasLength(1));
  });

  test('reset during an in-flight analysis discards its result', () async {
    final gate = Completer<DetectionOutcome>();
    final h = await _createHarness(detect: (_) => gate.future);

    final start = h.controller.start(
      imagePath: h.sourceImage.path,
      imageName: 'picked.jpg',
    );
    await _waitFor(() => h.detector.calls.isNotEmpty, reason: 'detector call');
    final owned = h.state.imagePath!;
    expect(await File(owned).exists(), isTrue);

    h.controller.reset();
    expect(h.state.status, ScanSessionStatus.idle);
    await _waitForFileGone(owned);

    gate.complete(DetectionOutcome.success(detection: _diseasedDetection()));
    await start;

    expect(h.state.status, ScanSessionStatus.idle);
    expect(h.state.result, isNull);
    expect(await h.history.read('farmer-1'), isEmpty);
    expect(h.requests, isEmpty);
  });

  test(
    'busy detector failure is reported and retry succeeds from owned photo',
    () async {
      final failure = DetectionOutcome.failure(
        error: 'Model gateway unavailable',
        httpStatus: 503,
      );
      final h = await _createHarness(detect: (_) async => failure);

      await h.controller.start(
        imagePath: h.sourceImage.path,
        imageName: 'picked.jpg',
      );

      final failed = h.state;
      expect(failed.status, ScanSessionStatus.failed);
      expect(failed.isFailed, isTrue);
      expect(failed.isRunning, isFalse);
      expect(failed.failureCode, 'busy');
      expect(failed.failureHttpStatus, 503);
      expect(failed.failureRaw, 'Model gateway unavailable');
      expect(failed.result, isNull);
      expect(failed.imagePath, isNotNull);
      expect(failed.imageName, 'picked.jpg');
      expect(await File(failed.imagePath!).exists(), isTrue);
      expect(await h.history.read('farmer-1'), isEmpty);
      expect(h.requests, isEmpty);
      expect(h.logs.entries, hasLength(1));
      expect(h.logs.entries.single.outcome.success, isFalse);
      expect(
        scanErrorMessage(
          my: false,
          code: failed.failureCode,
          rawError: failed.failureRaw,
          httpStatus: failed.failureHttpStatus,
        ),
        contains('busy'),
      );

      // Retrying reuses the session-owned copy and cleans up the old copy.
      h.detector.handler = (_) async =>
          DetectionOutcome.success(detection: _diseasedDetection());
      final retrySource = failed.imagePath!;
      await h.controller.start(imagePath: retrySource, imageName: 'picked.jpg');

      expect(h.state.status, ScanSessionStatus.completed);
      expect(h.state.failureCode, isNull);
      expect(h.state.imagePath, isNot(retrySource));
      await _waitForFileGone(retrySource);
      expect(await File(h.state.imagePath!).exists(), isTrue);
      expect(h.detector.calls.last, h.state.imagePath);
    },
  );

  test('non-busy detector failure keeps machine-readable error code', () async {
    final h = await _createHarness(
      detect: (_) async => DetectionOutcome.failure(
        error: 'Unreadable image',
        errorCode: 'imageInvalid',
      ),
    );

    await h.controller.start(
      imagePath: h.sourceImage.path,
      imageName: 'bad.jpg',
    );

    expect(h.state.status, ScanSessionStatus.failed);
    expect(h.state.failureCode, 'imageInvalid');
    expect(h.state.failureHttpStatus, isNull);
    expect(h.state.failureRaw, 'Unreadable image');
    expect(
      scanErrorMessage(my: false, code: h.state.failureCode),
      'This photo could not be read. Try another photo.',
    );
    expect(
      scanErrorMessage(my: true, code: h.state.failureCode),
      'ဓာတ်ပုံကို ဖတ်၍မရပါ။ အခြားဓာတ်ပုံဖြင့် ထပ်စမ်းပါ။',
    );
    expect(await h.history.read('farmer-1'), isEmpty);
  });

  test('detector exception becomes a friendly failure', () async {
    final h = await _createHarness(
      detect: (_) async => throw StateError('detector socket closed'),
    );

    await h.controller.start(
      imagePath: h.sourceImage.path,
      imageName: 'picked.jpg',
    );

    expect(h.state.status, ScanSessionStatus.failed);
    expect(h.state.failureRaw, contains('detector socket closed'));
    expect(h.state.failureCode, isNull);
    expect(h.logs.entries, hasLength(1));
    expect(h.logs.entries.single.outcome.success, isFalse);
    expect(h.requests, isEmpty);
  });

  test('history save failure keeps result and flags unsaved state', () async {
    final detection = _healthyDetection();
    final h = await _createHarness(
      history: _ThrowingScanHistory(),
      detect: (_) async => DetectionOutcome.success(detection: detection),
    );

    await h.controller.start(
      imagePath: h.sourceImage.path,
      imageName: 'picked.jpg',
    );

    final state = h.state;
    expect(state.status, ScanSessionStatus.completed);
    expect(state.result, same(detection));
    expect(state.savedToRecords, isFalse);
    expect(state.saveFailed, isTrue);
    expect(h.requests, isEmpty);
    expect(h.logs.entries, hasLength(1));
  });

  test('knowledge search failure falls back to cached documents', () async {
    final hit = _knowledgeHit(id: 'cached_hit');
    final suggestion = _suggestion();
    final knowledge = _FakeKnowledgeRepository(
      searchHandler: (query, cropType, limit) async =>
          throw StateError('network down'),
      cachedHandler: (query, cropType, limit) => KnowledgeSearchResult(
        query: query,
        hits: [hit],
        version: 2,
        fromCache: true,
      ),
    );
    final dataService = _FakeDiseaseDataService()..result = [suggestion];
    final h = await _createHarness(
      knowledge: knowledge,
      dataService: dataService,
      detect: (_) async =>
          DetectionOutcome.success(detection: _diseasedDetection()),
    );

    await h.controller.start(
      imagePath: h.sourceImage.path,
      imageName: 'picked.jpg',
    );

    final state = h.state;
    expect(state.status, ScanSessionStatus.completed);
    expect(state.knowledge?.fromCache, isTrue);
    expect(state.knowledge?.version, 2);
    expect(state.knowledge?.hits.single.chunk.id, 'cached_hit');
    expect(state.guidance, isNotEmpty);
    expect(state.guidance.first.chunkId, 'cached_hit');
    expect(state.suggestions, [suggestion]);
    expect(knowledge.searches, hasLength(1));
    expect(knowledge.cachedSearches, hasLength(1));
    expect(knowledge.cachedSearches.single.query, 'Rice blast');
    expect(knowledge.cachedSearches.single.cropType, 'Rice');
    expect(knowledge.cachedSearches.single.limit, 4);
    expect(dataService.receivedHits.single.single.chunk.id, 'cached_hit');
  });

  test(
    'empty crop-filtered search retries online without crop filter',
    () async {
      final hit = _knowledgeHit(id: 'broad_hit');
      final knowledge = _FakeKnowledgeRepository(
        searchHandler: (query, cropType, limit) async {
          if (cropType != null) {
            return KnowledgeSearchResult(query: query, hits: const []);
          }
          return KnowledgeSearchResult(query: query, hits: [hit], version: 5);
        },
      );
      final h = await _createHarness(
        knowledge: knowledge,
        detect: (_) async =>
            DetectionOutcome.success(detection: _diseasedDetection()),
      );

      await h.controller.start(
        imagePath: h.sourceImage.path,
        imageName: 'picked.jpg',
      );

      expect(knowledge.searches.map((s) => s.cropType).toList(), [
        'Rice',
        null,
      ]);
      expect(knowledge.searches.every((s) => s.query == 'Rice blast'), isTrue);
      expect(knowledge.cachedSearches, isEmpty);
      expect(h.state.status, ScanSessionStatus.completed);
      expect(h.state.knowledge?.hits.single.chunk.id, 'broad_hit');
    },
  );

  test(
    'empty cached crop-filtered search falls back to cached search',
    () async {
      final hit = _knowledgeHit(id: 'cached_broad');
      final knowledge = _FakeKnowledgeRepository(
        searchHandler: (query, cropType, limit) async => KnowledgeSearchResult(
          query: query,
          hits: const [],
          fromCache: true,
        ),
        cachedHandler: (query, cropType, limit) =>
            KnowledgeSearchResult(query: query, hits: [hit], fromCache: true),
      );
      final h = await _createHarness(
        knowledge: knowledge,
        detect: (_) async =>
            DetectionOutcome.success(detection: _diseasedDetection()),
      );

      await h.controller.start(
        imagePath: h.sourceImage.path,
        imageName: 'picked.jpg',
      );

      expect(knowledge.searches, hasLength(1));
      expect(knowledge.cachedSearches, hasLength(1));
      expect(knowledge.cachedSearches.single.query, 'Rice blast');
      expect(h.state.knowledge?.hits.single.chunk.id, 'cached_broad');
    },
  );

  test(
    'suggestion failure completes the scan and refreshSuggestions retries',
    () async {
      final suggestion = _suggestion();
      final dataService = _FakeDiseaseDataService()..fail = true;
      final knowledge = _FakeKnowledgeRepository(
        searchHandler: (query, cropType, limit) async =>
            KnowledgeSearchResult(query: query, hits: [_knowledgeHit()]),
      );
      final h = await _createHarness(
        knowledge: knowledge,
        dataService: dataService,
        detect: (_) async =>
            DetectionOutcome.success(detection: _diseasedDetection()),
      );

      await h.controller.start(
        imagePath: h.sourceImage.path,
        imageName: 'picked.jpg',
      );

      var state = h.state;
      expect(state.status, ScanSessionStatus.completed);
      expect(state.result, isNotNull);
      expect(state.knowledge?.hits, isNotEmpty);
      expect(state.guidance, isNotEmpty);
      expect(state.suggestions, isNull);
      expect(state.suggestionsBusy, isFalse);
      expect(state.suggestionsFailed, isTrue);
      expect(state.savedToRecords, isTrue);
      expect(state.saveFailed, isFalse);
      expect(dataService.calls, 1);

      // The scan is still saved with the knowledge and guidance it has.
      var saved = (await h.history.read('farmer-1')).single;
      expect(saved.details?.knowledge?.hits, hasLength(1));
      expect(saved.details?.guidance, isNotEmpty);
      expect(saved.details?.suggestions, isNull);
      expect(h.requests.where((request) => request.scans), hasLength(1));

      dataService.fail = false;
      dataService.result = [suggestion];
      await h.controller.refreshSuggestions();

      state = h.state;
      expect(state.status, ScanSessionStatus.completed);
      expect(state.suggestions, [suggestion]);
      expect(state.suggestionsBusy, isFalse);
      expect(state.suggestionsFailed, isFalse);
      expect(dataService.calls, 2);
      expect(dataService.receivedHits.last, hasLength(1));

      // Retry success updates the previously saved snapshot and requests a
      // cloud resync of the refreshed details.
      saved = (await h.history.read('farmer-1')).single;
      expect(saved.details?.knowledge?.hits, hasLength(1));
      expect(saved.details?.guidance, isNotEmpty);
      expect(saved.details?.suggestions, hasLength(1));
      expect(saved.details?.suggestions?.single.product.name, 'Fungicide Plus');
      expect(saved.details?.suggestions?.single.shop?.name, 'Taungoo Agro');
      expect(h.requests.where((request) => request.scans), hasLength(2));
    },
  );

  test(
    'knowledge lookup and cache failure still completes and saves the scan',
    () async {
      final suggestion = _suggestion();
      final dataService = _FakeDiseaseDataService()..result = [suggestion];
      final knowledge = _FakeKnowledgeRepository(
        searchHandler: (query, cropType, limit) async =>
            throw StateError('network down'),
        cachedHandler: (query, cropType, limit) =>
            throw StateError('cache corrupt'),
      );
      final h = await _createHarness(
        knowledge: knowledge,
        dataService: dataService,
        detect: (_) async =>
            DetectionOutcome.success(detection: _diseasedDetection()),
      );

      await h.controller.start(
        imagePath: h.sourceImage.path,
        imageName: 'picked.jpg',
      );

      final state = h.state;
      expect(state.status, ScanSessionStatus.completed);
      expect(state.knowledge?.hits, isEmpty);
      expect(state.knowledge?.fromCache, isTrue);
      expect(state.guidance, isEmpty);
      expect(state.suggestions, [suggestion]);
      expect(state.savedToRecords, isTrue);
      expect(state.saveFailed, isFalse);

      final saved = (await h.history.read('farmer-1')).single;
      expect(saved.result.disease, 'Rice blast');
      expect(saved.details?.knowledge?.hits, isEmpty);
      expect(saved.details?.guidance, isEmpty);
      expect(saved.details?.suggestions, hasLength(1));
      expect(saved.photo, isNotNull);
    },
  );

  test('scanErrorMessage maps every failure code in English and Myanmar', () {
    final codes = <String?>[
      'modelUnavailable',
      'projectorMissing',
      'visionUnsupported',
      'generationFailed',
      'emptyResponse',
      'invalidJson',
      'timeout',
      'imageInvalid',
      'storageFailed',
      null,
    ];
    for (final code in codes) {
      final en = scanErrorMessage(my: false, code: code);
      final my = scanErrorMessage(my: true, code: code);
      expect(en, isNotEmpty, reason: 'en for $code');
      expect(my, isNotEmpty, reason: 'my for $code');
      expect(my, isNot(en), reason: 'localized message for $code');
    }
    expect(
      scanErrorMessage(my: false, code: 'modelUnavailable'),
      contains('Offline crop check is not ready'),
    );
    expect(
      scanErrorMessage(my: false, code: 'modelUnavailable'),
      contains('Settings'),
    );
    expect(
      scanErrorMessage(my: true, code: 'projectorMissing'),
      contains('ဆက်တင်များ'),
    );
    expect(
      scanErrorMessage(my: false, code: 'storageFailed'),
      contains('Could not save'),
    );
    expect(
      scanErrorMessage(my: false, code: null),
      contains('Could not check this photo'),
    );
    for (final input in [
      scanErrorMessage(my: false, httpStatus: 503),
      scanErrorMessage(my: false, code: 'busy'),
      scanErrorMessage(my: false, rawError: 'upstream 503 unavailable'),
    ]) {
      expect(input, contains('busy right now'));
    }
    expect(scanErrorMessage(my: true, httpStatus: 503), contains('မအား'));
  });

  test('scanCompletionMessage covers failed, healthy and disease results', () {
    DiseaseDetection detection({
      String plant = 'Rice',
      String disease = 'Rice blast',
    }) => _diseasedDetection(plant: plant, disease: disease);

    final failed = const ScanSessionState(
      status: ScanSessionStatus.failed,
      failureCode: 'busy',
    );
    expect(
      scanCompletionMessage(failed, my: false),
      contains('could not finish'),
    );
    expect(scanCompletionMessage(failed, my: true), contains('မပြီးဆုံး'));

    final noResult = const ScanSessionState(
      status: ScanSessionStatus.completed,
    );
    expect(scanCompletionMessage(noResult, my: false), 'Crop check complete');
    expect(
      scanCompletionMessage(noResult, my: true),
      'သီးနှံစစ်ဆေးမှု ပြီးဆုံးပါပြီ',
    );

    final healthy = ScanSessionState(
      status: ScanSessionStatus.completed,
      result: _healthyDetection(),
    );
    expect(
      scanCompletionMessage(healthy, my: false),
      'Crop check complete — healthy plant',
    );
    expect(scanCompletionMessage(healthy, my: true), contains('ကျန်းမာနေ'));

    final diseased = ScanSessionState(
      status: ScanSessionStatus.completed,
      result: detection(),
    );
    expect(
      scanCompletionMessage(diseased, my: false),
      'Crop check complete — Rice blast',
    );
    expect(scanCompletionMessage(diseased, my: true), contains('Rice blast'));

    final unnamed = ScanSessionState(
      status: ScanSessionStatus.completed,
      result: detection(plant: '', disease: ''),
    );
    expect(
      scanCompletionMessage(unnamed, my: false),
      'Crop check complete — view result',
    );
    expect(
      scanCompletionMessage(unnamed, my: true),
      contains('ရလဒ်ကို ကြည့်ပါ'),
    );
  });
}

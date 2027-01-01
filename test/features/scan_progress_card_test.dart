import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:taung_thu_meit_swe/core/i18n/locale_controller.dart';
import 'package:taung_thu_meit_swe/core/services/ai/disease_detector.dart';
import 'package:taung_thu_meit_swe/core/services/backend/public_api_models.dart';
import 'package:taung_thu_meit_swe/core/services/disease/disease_data_service.dart';
import 'package:taung_thu_meit_swe/core/services/disease/knowledge_repository.dart';
import 'package:taung_thu_meit_swe/core/services/disease/knowledge_search.dart';
import 'package:taung_thu_meit_swe/core/services/disease/scan_session_controller.dart';
import 'package:taung_thu_meit_swe/core/theme/app_theme.dart';
import 'package:taung_thu_meit_swe/core/widgets/farm_ui_kit.dart';
import 'package:taung_thu_meit_swe/features/disease/disease_screen.dart';
import 'package:taung_thu_meit_swe/features/disease/scan_progress_card.dart';
import 'package:taung_thu_meit_swe/core/services/voice/offline_model_manager.dart';
import 'package:taung_thu_meit_swe/features/voice/services/voice_assistant_backend.dart';
import 'package:taung_thu_meit_swe/features/voice/voice_assistant_controller.dart';
import 'package:taung_thu_meit_swe/l10n/app_localizations.dart';

final Uint8List _transparentPng = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNkYAAAAAYAAjCB0C8AAAAASUVORK5CYII=',
);

class _ReadyVoiceBackend extends VoiceAssistantBackend {
  _ReadyVoiceBackend();

  @override
  Future<List<ModelDownloadStatus>> getOfflineDownloadStatus() async => [
    for (final key in kRequiredVoiceModelKeys)
      ModelDownloadStatus(
        key: key,
        downloadedBytes: 1,
        totalBytes: 1,
        ready: true,
        partialBytes: 0,
      ),
  ];

  @override
  Future<bool> areOfflineModelsReady() async => true;

  @override
  void pauseOfflineDownloads() {}

  @override
  Future<void> downloadOfflineModels(
    Function(String, int, int)? onProgress,
  ) async {}
}

class _FakeKnowledgeSync implements KnowledgeRepository {
  @override
  Future<KnowledgeSyncResult> syncIfNeeded({bool force = false}) async =>
      const KnowledgeSyncResult(
        version: 0,
        documentCount: 0,
        updated: false,
        offline: true,
      );

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _TestScanController extends ScanSessionController {
  _TestScanController(this._initial);
  final ScanSessionState _initial;
  final List<({String imagePath, String imageName})> started = [];

  @override
  ScanSessionState build() => _initial;

  @override
  Future<void> start({
    required String imagePath,
    required String imageName,
  }) async {
    started.add((imagePath: imagePath, imageName: imageName));
  }

  void emit(ScanSessionState next) {
    state = next;
  }
}

ScanSessionState _stateFor(
  ScanSessionStatus status, {
  String? imagePath,
  String? imageName,
  DateTime? startedAt,
  DiseaseDetection? result,
  KnowledgeSearchResult? knowledge,
  List<RagMedicationGuidance> guidance = const [],
  List<SuggestedProduct>? suggestions,
  bool savedToRecords = false,
  bool saveFailed = false,
  String? failureCode,
  String? failureRaw,
  int? failureHttpStatus,
}) {
  return ScanSessionState(
    generation: 1,
    status: status,
    imagePath: imagePath,
    imageName: imageName,
    startedAt:
        startedAt ?? (status == ScanSessionStatus.idle ? null : DateTime.now()),
    result: result,
    knowledge: knowledge,
    guidance: guidance,
    suggestions: suggestions,
    savedToRecords: savedToRecords,
    saveFailed: saveFailed,
    failureCode: failureCode,
    failureRaw: failureRaw,
    failureHttpStatus: failureHttpStatus,
  );
}

DiseaseDetection _detection({required bool healthy}) {
  return DiseaseDetection(
    plant: 'Rice',
    isHealthy: healthy,
    disease: healthy ? '' : 'Rice blast',
    confidence: 0.9,
    symptoms: healthy ? const [] : const ['Leaf spots'],
    treatment: healthy ? '' : 'Apply fungicide',
    prevention: 'Use resistant varieties',
    medications: const [],
    model: 'test-model',
    rawResponse: '',
    createdAt: DateTime.utc(2026, 12, 28),
  );
}

const String _guidanceText =
    'စပါးဂုတ်ကျိုးရောဂါအတွက် မန်ကိုဇက် မှိုသတ်ဆေးကို ဖျန်းပါ။';

RagMedicationGuidance _guidance() {
  return const RagMedicationGuidance(
    ingredient: 'မန်ကိုဇက်',
    detail: _guidanceText,
    sourceTitle: 'စပါးဂုတ်ကျိုးရောဂါ',
    source: 'Department of Agriculture',
    documentId: 'doc_rice',
    chunkId: 'chunk-1',
    score: 0.9,
  );
}

KnowledgeSearchHit _hit() {
  return const KnowledgeSearchHit(
    document: KnowledgeDocumentInfo(
      id: 'doc_rice',
      title: 'စပါးဂုတ်ကျိုးရောဂါ',
      category: 'disease',
      cropType: 'စပါး',
      language: 'my',
      source: 'Department of Agriculture',
      version: 1,
    ),
    chunk: KnowledgeChunk(
      id: 'chunk-1',
      documentId: 'doc_rice',
      position: 0,
      text: _guidanceText,
      embedding: [],
      documentVersion: 1,
    ),
    score: 0.9,
    snippet: _guidanceText,
    matchedTerms: ['မှိုသတ်ဆေး'],
  );
}

SuggestedProduct _suggestion() {
  return SuggestedProduct(
    product: Product(
      id: 'product-1',
      name: 'Fungicide Plus',
      category: 'မှိုသတ်ဆေး',
      price: 12000,
      stock: 4,
      unit: 'bottle',
      shopId: 'shop-1',
      available: true,
    ),
    shop: Shop(
      id: 'shop-1',
      name: 'Taungoo Agro',
      township: 'Taungoo',
      lat: 18.94,
      lng: 96.43,
      status: 'verified',
    ),
    matched: true,
  );
}

Future<SharedPreferences> _prefsFor(String locale) async {
  SharedPreferences.setMockInitialValues({
    'app_locale_code': locale,
    'farm_location_onboarding_done_v1': true,
    'farm_location_is_gps_v1': true,
    'farm_location_region_id_v1': 'bago',
    'farm_location_town_id_v1': 'taungoo',
    'farm_location_lat_v1': 18.942134,
    'farm_location_lng_v1': 96.4378,
  });
  return SharedPreferences.getInstance();
}

void _usePhoneSize(WidgetTester tester) {
  const size = Size(360, 800);
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  addTearDown(() => tester.binding.setSurfaceSize(null));
}

Future<void> _pumpCard(
  WidgetTester tester, {
  required String locale,
  required ScanProgressCard card,
}) async {
  _usePhoneSize(tester);
  await tester.binding.setSurfaceSize(const Size(360, 800));
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.light(languageCode: locale),
      locale: Locale(locale),
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      home: Scaffold(
        body: SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: card,
          ),
        ),
      ),
    ),
  );
  await tester.pump();
}

Future<void> _pumpDisease(
  WidgetTester tester, {
  required String locale,
  required _TestScanController controller,
}) async {
  _usePhoneSize(tester);
  final prefs = await _prefsFor(locale);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        knowledgeRepositoryProvider.overrideWithValue(_FakeKnowledgeSync()),
        voiceBackendProvider.overrideWithValue(_ReadyVoiceBackend()),
        scanSessionControllerProvider.overrideWith(() => controller),
      ],
      child: MaterialApp(
        theme: AppTheme.light(languageCode: locale),
        locale: Locale(locale),
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        home: const DiseaseScreen(),
      ),
    ),
  );
  await tester.pump();
  await tester.pump();
}

File _tempPhoto() {
  final dir = Directory.systemTemp.createTempSync('disease_progress_');
  addTearDown(() {
    if (dir.existsSync()) dir.deleteSync(recursive: true);
  });
  final file = File('${dir.path}/leaf.png')..writeAsBytesSync(_transparentPng);
  return file;
}

void main() {
  testWidgets('Disease screen has no GPS refresh action in the AppBar', (
    tester,
  ) async {
    final controller = _TestScanController(_stateFor(ScanSessionStatus.idle));
    await _pumpDisease(tester, locale: 'en', controller: controller);
    expect(tester.takeException(), isNull);

    expect(find.byIcon(Icons.my_location), findsNothing);
    final appBar = tester.widget<AppBar>(find.byType(AppBar));
    expect(appBar.actions ?? const [], isEmpty);
  });

  test('stage copy and progress values are deterministic in EN and MY', () {
    expect(scanStageTitle(ScanSessionStatus.idle, my: false), 'Crop check');
    expect(scanStageSubtitle(ScanSessionStatus.idle, my: false), '');
    expect(
      scanStageTitle(ScanSessionStatus.analyzing, my: false),
      'Thinking about your photo…',
    );
    expect(
      scanStageSubtitle(ScanSessionStatus.analyzing, my: false),
      'Checking leaf color, spots and shape.',
    );
    expect(
      scanStageTitle(ScanSessionStatus.knowledge, my: false),
      'Checking knowledge-base guidance…',
    );
    expect(
      scanStageTitle(ScanSessionStatus.suggestions, my: false),
      'Finding products in nearby shops…',
    );
    expect(
      scanStageTitle(ScanSessionStatus.completed, my: false),
      'Crop check complete',
    );
    expect(
      scanStageTitle(ScanSessionStatus.failed, my: false),
      'Crop check could not finish',
    );

    for (final status in ScanSessionStatus.values) {
      final en = scanStageTitle(status, my: false);
      final my = scanStageTitle(status, my: true);
      expect(en, isNotEmpty);
      expect(my, isNotEmpty);
      expect(my, isNot(en));
      if (status != ScanSessionStatus.idle) {
        expect(scanStageSubtitle(status, my: false), isNotEmpty);
        expect(scanStageSubtitle(status, my: true), isNotEmpty);
      }
    }

    expect(scanStageProgress(ScanSessionStatus.idle), 0);
    expect(scanStageProgress(ScanSessionStatus.analyzing), 0.35);
    expect(scanStageProgress(ScanSessionStatus.knowledge), 0.65);
    expect(scanStageProgress(ScanSessionStatus.suggestions), 0.85);
    expect(scanStageProgress(ScanSessionStatus.completed), 1);
    expect(scanStageProgress(ScanSessionStatus.failed), 0);
    expect(
      scanStageProgress(ScanSessionStatus.analyzing),
      lessThan(scanStageProgress(ScanSessionStatus.knowledge)),
    );
    expect(
      scanStageProgress(ScanSessionStatus.knowledge),
      lessThan(scanStageProgress(ScanSessionStatus.suggestions)),
    );
    expect(
      scanStageProgress(ScanSessionStatus.suggestions),
      lessThan(scanStageProgress(ScanSessionStatus.completed)),
    );
  });

  test('formatScanElapsed formats durations as mm:ss', () {
    expect(formatScanElapsed(Duration.zero), '00:00');
    expect(formatScanElapsed(const Duration(milliseconds: 600)), '00:00');
    expect(formatScanElapsed(const Duration(seconds: 59)), '00:59');
    expect(formatScanElapsed(const Duration(seconds: 60)), '01:00');
    expect(formatScanElapsed(const Duration(seconds: 65)), '01:05');
    expect(formatScanElapsed(const Duration(minutes: 12, seconds: 7)), '12:07');
    expect(
      formatScanElapsed(const Duration(hours: 1, minutes: 2, seconds: 3)),
      '62:03',
    );
    expect(formatScanElapsed(const Duration(seconds: -5)), '00:00');
  });

  for (final locale in ['en', 'my']) {
    testWidgets('ScanProgressCard shows staged progress at 360px ($locale)', (
      tester,
    ) async {
      var viewTaps = 0;
      final state = _stateFor(
        ScanSessionStatus.analyzing,
        startedAt: DateTime.now(),
      );
      await _pumpCard(
        tester,
        locale: locale,
        card: ScanProgressCard(
          state: state,
          showLeaveNote: true,
          keyPrefix: 'unit',
          onView: () => viewTaps++,
        ),
      );

      final my = locale == 'my';
      final stage = find.byKey(const ValueKey('unit_stage'));
      final elapsed = find.byKey(const ValueKey('unit_elapsed'));
      final viewButton = find.byKey(const ValueKey('unit_view_button'));
      expect(stage, findsOneWidget);
      expect(elapsed, findsOneWidget);
      expect(viewButton, findsOneWidget);
      expect(
        tester.widget<Text>(stage).data,
        scanStageTitle(ScanSessionStatus.analyzing, my: my),
      );
      expect(
        tester.widget<Text>(elapsed).data,
        matches(RegExp(r'^\d{2}:\d{2}$')),
      );
      expect(
        find.text(
          my
              ? 'ဤစာမျက်နှာမှ ထွက်သွားနိုင်ပါသည် — စစ်ဆေးမှုသည် နောက်ခံတွင် ဆက်လက်လုပ်ဆောင်နေပါမည်။'
              : 'You can leave this screen — checking keeps running in the background.',
        ),
        findsOneWidget,
      );
      expect(find.text(my ? 'ကြည့်ရန်' : 'View'), findsOneWidget);

      final ring = tester.widget<CircularProgressIndicator>(
        find.descendant(
          of: find.byType(ScanProgressCard),
          matching: find.byType(CircularProgressIndicator),
        ),
      );
      expect(ring.value, 0.35);

      final cardRect = tester.getRect(find.byType(ScanProgressCard));
      expect(cardRect.left, greaterThanOrEqualTo(16));
      expect(cardRect.right, lessThanOrEqualTo(344.1));
      expect(cardRect.width, lessThanOrEqualTo(328.1));
      expect(tester.takeException(), isNull);

      await tester.tap(viewButton);
      await tester.pump();
      expect(viewTaps, 1);
      expect(tester.takeException(), isNull);

      // Dispose the tree so the periodic elapsed ticker is cancelled.
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
    });
  }

  testWidgets('ScanProgressCard elapsed timer recomputes from real time', (
    tester,
  ) async {
    final startedAt = DateTime.now();
    await _pumpCard(
      tester,
      locale: 'en',
      card: ScanProgressCard(
        state: _stateFor(ScanSessionStatus.analyzing, startedAt: startedAt),
        keyPrefix: 'timer',
      ),
    );

    int elapsedSeconds() {
      final text = tester
          .widget<Text>(find.byKey(const ValueKey('timer_elapsed')))
          .data!;
      final parts = text.split(':').map(int.parse).toList();
      return parts[0] * 60 + parts[1];
    }

    final initial = elapsedSeconds();
    expect(initial, lessThanOrEqualTo(1));

    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 1150)),
    );
    await tester.pump(const Duration(seconds: 1));
    final after = elapsedSeconds();
    expect(after, greaterThanOrEqualTo(initial + 1));

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });

  testWidgets('ScanProgressCard renders every status without overflow', (
    tester,
  ) async {
    for (final status in ScanSessionStatus.values) {
      await _pumpCard(
        tester,
        locale: 'my',
        card: ScanProgressCard(
          state: _stateFor(
            status,
            startedAt: DateTime.now().subtract(const Duration(minutes: 3)),
          ),
          compact: status == ScanSessionStatus.suggestions,
          showLeaveNote: status == ScanSessionStatus.knowledge,
          keyPrefix: 'status_${status.name}',
        ),
      );
      expect(
        find.byKey(ValueKey('status_${status.name}_stage')),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
      expect(
        tester.getRect(find.byType(ScanProgressCard)).right,
        lessThanOrEqualTo(344.1),
      );
    }
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });

  testWidgets(
    'Disease screen shows staged progress and leave note while running',
    (tester) async {
      final photo = _tempPhoto();
      final controller = _TestScanController(
        _stateFor(
          ScanSessionStatus.knowledge,
          imagePath: photo.path,
          imageName: 'leaf.png',
        ),
      );
      await _pumpDisease(tester, locale: 'en', controller: controller);

      expect(
        find.byKey(const Key('disease_scan_progress_card')),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('disease_scan_progress_stage')),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('disease_scan_progress_elapsed')),
        findsOneWidget,
      );
      expect(find.text('Checking knowledge-base guidance…'), findsOneWidget);
      expect(
        find.text(
          'You can leave this screen — checking keeps running in the background.',
        ),
        findsOneWidget,
      );
      expect(find.text('Analyzing…'), findsOneWidget);
      final progress = tester.widget<CircularProgressIndicator>(
        find.descendant(
          of: find.byKey(const Key('disease_scan_progress_card')),
          matching: find.byType(CircularProgressIndicator),
        ),
      );
      expect(progress.value, 0.65);

      final scanButton = tester.widget<FilledButton>(
        find.byWidgetPredicate((widget) => widget is FilledButton),
      );
      expect(scanButton.onPressed, isNull);
      expect(find.byType(FarmGlassSurface), findsWidgets);
      expect(tester.takeException(), isNull);

      // Switching to a non-running state removes the card and its ticker.
      controller.emit(
        _stateFor(
          ScanSessionStatus.failed,
          imagePath: photo.path,
          imageName: 'leaf.png',
          failureCode: 'busy',
          failureHttpStatus: 503,
        ),
      );
      await tester.pump();
      expect(find.byKey(const Key('disease_scan_progress_card')), findsNothing);
      expect(tester.takeException(), isNull);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
    },
  );

  testWidgets('Disease failure retries using the session-owned photo', (
    tester,
  ) async {
    final photo = _tempPhoto();
    final controller = _TestScanController(
      _stateFor(
        ScanSessionStatus.failed,
        imagePath: photo.path,
        imageName: 'session-owned.png',
        failureCode: 'busy',
        failureHttpStatus: 503,
      ),
    );
    await _pumpDisease(tester, locale: 'en', controller: controller);

    expect(
      find.text(
        'Crop check is busy right now. Wait a moment and try this photo again.',
      ),
      findsOneWidget,
    );
    expect(find.text('Try again'), findsOneWidget);

    await tester.tap(find.text('Try again'));
    await tester.pump();
    expect(controller.started, [
      (imagePath: photo.path, imageName: 'session-owned.png'),
    ]);
    expect(tester.takeException(), isNull);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });

  testWidgets(
    'Disease completed scan shows result, knowledge and suggestions',
    (tester) async {
      final photo = _tempPhoto();
      final controller = _TestScanController(
        _stateFor(
          ScanSessionStatus.completed,
          imagePath: photo.path,
          imageName: 'leaf.png',
          result: _detection(healthy: false),
          knowledge: KnowledgeSearchResult(
            query: 'Rice blast',
            hits: [_hit()],
            version: 1,
            fromCache: true,
          ),
          guidance: [_guidance()],
          suggestions: [_suggestion()],
          savedToRecords: true,
        ),
      );
      await _pumpDisease(tester, locale: 'en', controller: controller);

      expect(find.byKey(const Key('disease_scan_progress_card')), findsNothing);
      expect(find.byType(DiseaseResultCard), findsOneWidget);
      expect(find.byType(KnowledgeEvidenceCard), findsOneWidget);
      expect(find.text('Saved to Farm records'), findsOneWidget);
      expect(find.textContaining('စပါးဂုတ်ကျိုးရောဂါ'), findsWidgets);
      expect(find.byType(FarmGlassSurface), findsOneWidget);

      final scrollable = find
          .descendant(
            of: find.byType(DiseaseScreen),
            matching: find.byType(Scrollable),
          )
          .first;
      await tester.scrollUntilVisible(
        find.text('Fungicide Plus'),
        300,
        scrollable: scrollable,
      );
      await tester.pump();
      expect(find.text('Fungicide Plus'), findsOneWidget);
      expect(find.text('Taungoo Agro'), findsOneWidget);
      expect(tester.takeException(), isNull);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
    },
  );

  testWidgets(
    'Disease healthy scan shows saved result without RAG or products',
    (tester) async {
      final photo = _tempPhoto();
      final controller = _TestScanController(
        _stateFor(
          ScanSessionStatus.completed,
          imagePath: photo.path,
          imageName: 'leaf.png',
          result: _detection(healthy: true),
          savedToRecords: true,
        ),
      );
      await _pumpDisease(tester, locale: 'en', controller: controller);

      expect(find.byType(DiseaseResultCard), findsOneWidget);
      expect(find.text('Saved to Farm records'), findsOneWidget);
      expect(find.byType(KnowledgeEvidenceCard), findsNothing);
      expect(find.text('Fungicide Plus'), findsNothing);
      expect(find.byKey(const Key('disease_scan_progress_card')), findsNothing);
      expect(find.byType(FarmGlassSurface), findsOneWidget);
      expect(tester.takeException(), isNull);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
    },
  );
}

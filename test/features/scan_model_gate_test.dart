import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:taung_thu_meit_swe/core/i18n/locale_controller.dart';
import 'package:taung_thu_meit_swe/core/services/disease/knowledge_repository.dart';
import 'package:taung_thu_meit_swe/core/services/disease/scan_session_controller.dart';
import 'package:taung_thu_meit_swe/core/services/voice/offline_model_manager.dart';
import 'package:taung_thu_meit_swe/core/theme/app_theme.dart';
import 'package:taung_thu_meit_swe/features/disease/disease_screen.dart';
import 'package:taung_thu_meit_swe/features/voice/services/voice_assistant_backend.dart';
import 'package:taung_thu_meit_swe/features/voice/voice_assistant_controller.dart';
import 'package:taung_thu_meit_swe/l10n/app_localizations.dart';

const _modelTotals = <String, int>{
  'nara-sar': 100,
  'nara-mini-v1': 200,
  'gemma-3-4b-it-q4': 300,
};

class _FakeVoiceBackend extends VoiceAssistantBackend {
  bool ready = false;
  Completer<void>? gate;

  @override
  Future<List<ModelDownloadStatus>> getOfflineDownloadStatus() async => [
    for (final entry in _modelTotals.entries)
      ModelDownloadStatus(
        key: entry.key,
        downloadedBytes: ready
            ? entry.value
            : entry.key == 'nara-sar'
            ? 40
            : 0,
        totalBytes: entry.value,
        ready: ready,
        partialBytes: ready || entry.key != 'nara-sar' ? 0 : 40,
      ),
  ];

  @override
  Future<bool> areOfflineModelsReady() async => ready;

  @override
  Future<void> downloadOfflineModels(
    Function(String, int, int)? onProgress,
  ) async {
    onProgress?.call('nara-sar', 40, _modelTotals['nara-sar']!);
    final current = gate;
    if (current != null) await current.future;
    ready = true;
    for (final entry in _modelTotals.entries) {
      onProgress?.call(entry.key, entry.value, entry.value);
    }
  }

  @override
  void pauseOfflineDownloads() {}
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

class _RecordingScanController extends ScanSessionController {
  _RecordingScanController(this._initial);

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
}

Future<void> _pumpDisease(
  WidgetTester tester, {
  required String locale,
  required _FakeVoiceBackend backend,
  required _RecordingScanController controller,
}) async {
  tester.view.physicalSize = const Size(360, 800);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.binding.setSurfaceSize(const Size(360, 800));
  addTearDown(() => tester.binding.setSurfaceSize(null));

  SharedPreferences.setMockInitialValues({
    'app_locale_code': locale,
    'farm_location_onboarding_done_v1': true,
    'farm_location_is_gps_v1': true,
    'farm_location_region_id_v1': 'bago',
    'farm_location_town_id_v1': 'taungoo',
    'farm_location_lat_v1': 18.942134,
    'farm_location_lng_v1': 96.4378,
  });
  final prefs = await SharedPreferences.getInstance();

  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        knowledgeRepositoryProvider.overrideWithValue(_FakeKnowledgeSync()),
        voiceBackendProvider.overrideWithValue(backend),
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
  await tester.pumpAndSettle();
}

_RecordingScanController _readyToScanController() {
  return _RecordingScanController(
    const ScanSessionState(imagePath: '/tmp/leaf.jpg', imageName: 'leaf.jpg'),
  );
}

void main() {
  for (final locale in ['en', 'my']) {
    testWidgets(
      'scan shows a clear error while offline AI is downloading ($locale)',
      (tester) async {
        final backend = _FakeVoiceBackend()..gate = Completer<void>();
        final controller = _readyToScanController();
        await _pumpDisease(
          tester,
          locale: locale,
          backend: backend,
          controller: controller,
        );
        expect(tester.takeException(), isNull);

        final container = ProviderScope.containerOf(
          tester.element(find.byType(DiseaseScreen)),
        );
        unawaited(
          container
              .read(voiceAssistantControllerProvider.notifier)
              .startDownload(),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 50));
        expect(
          container.read(voiceAssistantControllerProvider).isDownloading,
          isTrue,
        );

        await tester.tap(
          find.text(locale == 'my' ? 'ရောဂါစစ်ဆေးရန်' : 'Scan for disease'),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 50));

        expect(controller.started, isEmpty);
        expect(
          find.byKey(const Key('disease_model_gate_error')),
          findsOneWidget,
        );
        expect(
          find.textContaining(
            locale == 'my'
                ? 'ဒေါင်းလုဒ်လုပ်နေဆဲ'
                : 'Offline AI is still downloading',
          ),
          findsOneWidget,
        );
        expect(find.textContaining('(7%)'), findsOneWidget);
        expect(
          find.byKey(const Key('disease_model_gate_retry')),
          findsOneWidget,
        );
        expect(tester.takeException(), isNull);

        backend.gate!.complete();
        backend.gate = null;
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 50));
        await tester.pumpAndSettle();

        expect(find.byKey(const Key('disease_model_gate_error')), findsNothing);
        await tester.tap(
          find.text(locale == 'my' ? 'ရောဂါစစ်ဆေးရန်' : 'Scan for disease'),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 50));
        expect(controller.started, hasLength(1));
        expect(controller.started.single.imagePath, '/tmp/leaf.jpg');
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets('dismissing the download prompt shows a clear scan error', (
    tester,
  ) async {
    final backend = _FakeVoiceBackend();
    final controller = _readyToScanController();
    await _pumpDisease(
      tester,
      locale: 'en',
      backend: backend,
      controller: controller,
    );

    await tester.tap(find.text('Scan for disease'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('offline_download_prompt')), findsOneWidget);

    await tester.tap(find.byKey(const Key('offline_download_prompt_cancel')));
    await tester.pumpAndSettle();

    expect(controller.started, isEmpty);
    expect(find.byKey(const Key('disease_model_gate_error')), findsOneWidget);
    expect(
      find.textContaining('Offline AI is not downloaded yet'),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });
}

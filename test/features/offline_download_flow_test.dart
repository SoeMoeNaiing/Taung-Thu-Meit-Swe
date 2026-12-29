import 'dart:async';
import 'dart:typed_data';

import 'package:appwrite/models.dart' as models;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:taung_thu_meit_swe/core/i18n/locale_controller.dart';
import 'package:taung_thu_meit_swe/core/models/weather_snapshot.dart';
import 'package:taung_thu_meit_swe/core/services/backend/announcements_repository.dart';
import 'package:taung_thu_meit_swe/core/services/backend/public_api_models.dart';
import 'package:taung_thu_meit_swe/core/services/recovery/recovery_code_provider.dart';
import 'package:taung_thu_meit_swe/core/services/recovery/recovery_code_service.dart';
import 'package:taung_thu_meit_swe/core/services/shops/shop_catalog.dart';
import 'package:taung_thu_meit_swe/core/services/sync/pending_sync_provider.dart';
import 'package:taung_thu_meit_swe/core/services/voice/offline_model_manager.dart';
import 'package:taung_thu_meit_swe/core/services/weather/weather_provider.dart';
import 'package:taung_thu_meit_swe/core/theme/app_theme.dart';
import 'package:taung_thu_meit_swe/features/home/home_screen.dart';
import 'package:taung_thu_meit_swe/features/market/market_repository.dart';
import 'package:taung_thu_meit_swe/features/observations/observations_controller.dart';
import 'package:taung_thu_meit_swe/features/settings/settings_screen.dart';
import 'package:taung_thu_meit_swe/features/voice/services/voice_assistant_backend.dart';
import 'package:taung_thu_meit_swe/features/voice/voice_assistant_controller.dart';
import 'package:taung_thu_meit_swe/l10n/app_localizations.dart';

const _modelTotals = <String, int>{
  'nara-sar': 100,
  'nara-mini-v1': 200,
  'gemma-3-4b-it-q4': 300,
};

List<ModelDownloadStatus> _statuses({
  int partialBytes = 0,
  bool ready = false,
}) {
  return [
    for (final entry in _modelTotals.entries)
      ModelDownloadStatus(
        key: entry.key,
        downloadedBytes: ready
            ? entry.value
            : entry.key == 'nara-sar'
            ? partialBytes
            : 0,
        totalBytes: entry.value,
        ready: ready,
        partialBytes: ready || entry.key != 'nara-sar' ? 0 : partialBytes,
      ),
  ];
}

class _FakeVoiceBackend extends VoiceAssistantBackend {
  _FakeVoiceBackend({List<ModelDownloadStatus>? statuses})
    : statuses = statuses ?? _statuses();

  List<ModelDownloadStatus> statuses;
  int downloadCalls = 0;
  int pauseCalls = 0;
  bool failOnce = false;
  Completer<void>? gate;
  static const int _nextPartial = 40;

  void completeGate() {
    final current = gate;
    gate = null;
    if (current != null && !current.isCompleted) current.complete();
  }

  @override
  Future<List<ModelDownloadStatus>> getOfflineDownloadStatus() async =>
      statuses;

  @override
  Future<bool> areOfflineModelsReady() async =>
      statuses.every((status) => status.ready);

  @override
  Future<void> downloadOfflineModels(
    Function(String, int, int)? onProgress,
  ) async {
    downloadCalls++;
    if (failOnce) {
      failOnce = false;
      statuses = _statuses(partialBytes: _nextPartial);
      onProgress?.call('nara-sar', _nextPartial, _modelTotals['nara-sar']!);
      throw Exception('network down');
    }
    onProgress?.call('nara-sar', _nextPartial, _modelTotals['nara-sar']!);
    final currentGate = gate;
    if (currentGate != null) {
      try {
        await currentGate.future;
      } on ModelDownloadPaused {
        statuses = _statuses(partialBytes: _nextPartial);
        rethrow;
      }
    }
    statuses = _statuses(ready: true);
    for (final entry in _modelTotals.entries) {
      onProgress?.call(entry.key, entry.value, entry.value);
    }
  }

  @override
  void pauseOfflineDownloads() {
    pauseCalls++;
    final current = gate;
    gate = null;
    if (current != null && !current.isCompleted) {
      current.completeError(const ModelDownloadPaused('nara-sar'));
    }
  }
}

class _EmptyMarket implements MarketRepository {
  @override
  bool owns(models.Row row) => false;

  @override
  Future<List<models.Row>> list() async => const [];

  @override
  Future<MarketPage> listPage({String? cursor, int limit = 12}) async =>
      const MarketPage(rows: [], hasMore: false, nextCursor: null);

  @override
  Future<Uint8List> photo(String id) => throw UnimplementedError();

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Future<void> _usePhoneSize(WidgetTester tester) async {
  tester.view.physicalSize = const Size(360, 800);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.binding.setSurfaceSize(const Size(360, 800));
  addTearDown(() => tester.binding.setSurfaceSize(null));
}

Future<void> _pumpHome(
  WidgetTester tester, {
  required _FakeVoiceBackend backend,
  String locale = 'en',
}) async {
  await _usePhoneSize(tester);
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
        userObservationsStreamProvider.overrideWith((_) => Stream.value([])),
        extraPendingSyncCountProvider.overrideWith((ref) async => 0),
        shopCatalogProvider.overrideWith(
          (ref) async => const ShopCatalog(products: [], shops: []),
        ),
        currentWeatherProvider.overrideWith(
          (ref) async => WeatherSnapshot(
            temperatureCelsius: 30,
            weatherCode: 0,
            fetchedAt: DateTime.utc(2026, 12, 29),
            rainChancePercent: 5,
          ),
        ),
        announcementsProvider.overrideWith(
          (ref) async => const <Announcement>[],
        ),
        marketProvider.overrideWithValue(_EmptyMarket()),
        voiceBackendProvider.overrideWithValue(backend),
      ],
      child: MaterialApp(
        theme: AppTheme.light(languageCode: locale),
        locale: Locale(locale),
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        home: const HomeScreen(),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _pumpSettings(
  WidgetTester tester, {
  required _FakeVoiceBackend backend,
  String locale = 'en',
}) async {
  await _usePhoneSize(tester);
  SharedPreferences.setMockInitialValues({'app_locale_code': locale});
  final prefs = await SharedPreferences.getInstance();
  final localRecovery = LocalRecoveryCodeService(
    readString: (key) async => prefs.getString(key),
    writeString: (key, value) => prefs.setString(key, value),
  );
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        recoveryCodeServiceProvider.overrideWithValue(localRecovery),
        userObservationsStreamProvider.overrideWith((_) => Stream.value([])),
        extraPendingSyncCountProvider.overrideWith((ref) async => 0),
        voiceBackendProvider.overrideWithValue(backend),
      ],
      child: MaterialApp(
        theme: AppTheme.light(languageCode: locale),
        locale: Locale(locale),
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        home: const SettingsScreen(),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _scrollToVoice(WidgetTester tester) async {
  final homeList = find
      .descendant(of: find.byType(HomeScreen), matching: find.byType(ListView))
      .first;
  final scrollable = find
      .descendant(of: homeList, matching: find.byType(Scrollable))
      .first;
  await tester.scrollUntilVisible(
    find.byKey(const Key('voice_talker_button')),
    240,
    scrollable: scrollable,
  );
  await tester.pumpAndSettle();
}

Future<void> _tapKey(WidgetTester tester, Key key) async {
  final finder = find.byKey(key);
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets(
    'Home shows a static download entry that turns into progress then leaves no trace',
    (tester) async {
      final backend = _FakeVoiceBackend();
      await _pumpHome(tester, backend: backend);
      expect(tester.takeException(), isNull);

      // Not downloaded yet: one compact entry inside the Home voice card.
      expect(find.byKey(const Key('offline_download_section')), findsOneWidget);
      expect(
        find.byKey(const Key('offline_download_download_button')),
        findsOneWidget,
      );
      expect(find.byKey(const Key('offline_download_progress')), findsNothing);
      expect(find.byKey(const Key('offline_download_resource')), findsNothing);
      expect(find.byKey(const Key('voice_download_panel')), findsNothing);
      expect(find.byKey(const Key('voice_downloaded_state')), findsNothing);

      await _scrollToVoice(tester);
      backend.gate = Completer<void>();
      await _tapKey(tester, const Key('offline_download_download_button'));
      expect(tester.takeException(), isNull);
      expect(backend.downloadCalls, 1);
      expect(find.byKey(const Key('offline_download_section')), findsOneWidget);
      expect(
        find.byKey(const Key('offline_download_download_button')),
        findsNothing,
      );
      expect(
        find.byKey(const Key('offline_download_pause_button')),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('offline_download_progress')),
        findsOneWidget,
      );
      expect(find.byKey(const Key('offline_download_status')), findsOneWidget);
      // The section is static inside the voice card, not floating over tabs.
      expect(find.byKey(const Key('voice_talker_button')), findsOneWidget);
      expect(find.byKey(const Key('offline_download_resource')), findsNothing);

      await tester.tap(
        find.descendant(
          of: find.byType(NavigationBar),
          matching: find.byIcon(Icons.storefront_outlined),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.byKey(const Key('offline_download_section')), findsNothing);
      expect(
        find.byKey(const Key('offline_download_pause_button')),
        findsNothing,
      );

      await tester.tap(
        find.descendant(
          of: find.byType(NavigationBar),
          matching: find.byIcon(Icons.home_outlined),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('offline_download_section')), findsOneWidget);

      backend.completeGate();
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.byKey(const Key('offline_download_section')), findsNothing);
      expect(find.byKey(const Key('offline_download_progress')), findsNothing);
      expect(find.byKey(const Key('offline_download_status')), findsNothing);
      expect(
        find.byKey(const Key('offline_download_pause_button')),
        findsNothing,
      );
      expect(find.byKey(const Key('voice_download_panel')), findsNothing);
      expect(find.byKey(const Key('voice_downloaded_state')), findsNothing);
      expect(find.textContaining('Saved offline'), findsNothing);
      expect(find.textContaining('Download once'), findsNothing);
    },
  );

  testWidgets('voice prompt starts inline download and completion hides it', (
    tester,
  ) async {
    final backend = _FakeVoiceBackend();
    await _pumpHome(tester, backend: backend);
    expect(tester.takeException(), isNull);
    expect(find.byKey(const Key('offline_download_section')), findsOneWidget);

    await _scrollToVoice(tester);
    await tester.tap(find.byKey(const Key('voice_talker_button')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('offline_download_prompt')), findsOneWidget);
    expect(find.text('Download offline AI?'), findsOneWidget);

    backend.gate = Completer<void>();
    await tester.tap(find.byKey(const Key('offline_download_prompt_confirm')));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(backend.downloadCalls, 1);
    expect(find.byKey(const Key('offline_download_prompt')), findsNothing);
    expect(find.byKey(const Key('offline_download_section')), findsOneWidget);
    expect(
      find.byKey(const Key('offline_download_pause_button')),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: find.byKey(const Key('offline_download_section')),
        matching: find.byKey(const Key('offline_download_progress')),
      ),
      findsOneWidget,
    );
    expect(find.byKey(const Key('offline_download_status')), findsOneWidget);

    backend.completeGate();
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.byKey(const Key('offline_download_section')), findsNothing);
    expect(find.byKey(const Key('offline_download_resource')), findsNothing);
  });

  testWidgets('failed download shows Retry and retry completes cleanly', (
    tester,
  ) async {
    final backend = _FakeVoiceBackend()..failOnce = true;
    await _pumpHome(tester, backend: backend);

    await _scrollToVoice(tester);
    await tester.tap(find.byKey(const Key('voice_talker_button')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('offline_download_prompt_confirm')));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    expect(backend.downloadCalls, 1);
    expect(find.byKey(const Key('offline_download_section')), findsOneWidget);
    expect(
      find.byKey(const Key('offline_download_retry_button')),
      findsOneWidget,
    );
    expect(
      find.byKey(const Key('offline_download_continue_button')),
      findsNothing,
    );
    expect(find.byKey(const Key('offline_download_status')), findsOneWidget);

    await _tapKey(tester, const Key('offline_download_retry_button'));
    expect(tester.takeException(), isNull);
    expect(backend.downloadCalls, 2);
    expect(find.byKey(const Key('offline_download_section')), findsNothing);
    expect(find.byKey(const Key('voice_download_panel')), findsNothing);
    expect(find.byKey(const Key('voice_downloaded_state')), findsNothing);
  });

  testWidgets('pause shows Continue and continuing finishes without a trace', (
    tester,
  ) async {
    final backend = _FakeVoiceBackend();
    await _pumpHome(tester, backend: backend);

    await _scrollToVoice(tester);
    await tester.tap(find.byKey(const Key('voice_talker_button')));
    await tester.pumpAndSettle();
    backend.gate = Completer<void>();
    await tester.tap(find.byKey(const Key('offline_download_prompt_confirm')));
    await tester.pumpAndSettle();

    await _tapKey(tester, const Key('offline_download_pause_button'));
    expect(tester.takeException(), isNull);
    expect(backend.pauseCalls, 1);
    expect(
      find.byKey(const Key('offline_download_continue_button')),
      findsOneWidget,
    );
    expect(
      find.byKey(const Key('offline_download_pause_button')),
      findsNothing,
    );

    await _tapKey(tester, const Key('offline_download_continue_button'));
    expect(tester.takeException(), isNull);
    expect(backend.downloadCalls, 2);
    expect(find.byKey(const Key('offline_download_section')), findsNothing);
  });

  for (final locale in ['en', 'my']) {
    testWidgets(
      'resumable partial on launch shows Continue at 360px ($locale)',
      (tester) async {
        final backend = _FakeVoiceBackend(
          statuses: _statuses(partialBytes: 40),
        );
        await _pumpHome(tester, backend: backend, locale: locale);
        expect(tester.takeException(), isNull);

        expect(
          find.byKey(const Key('offline_download_section')),
          findsOneWidget,
        );
        expect(
          find.byKey(const Key('offline_download_continue_button')),
          findsOneWidget,
        );
        expect(tester.takeException(), isNull);

        await _tapKey(tester, const Key('offline_download_continue_button'));
        expect(tester.takeException(), isNull);
        expect(backend.downloadCalls, 1);
        expect(find.byKey(const Key('offline_download_section')), findsNothing);
      },
    );
  }

  testWidgets(
    'Settings offline AI card downloads, pauses, continues and calms once ready',
    (tester) async {
      final backend = _FakeVoiceBackend();
      await _pumpSettings(tester, backend: backend);
      expect(tester.takeException(), isNull);

      final settingsScroll = find
          .descendant(
            of: find.byType(SettingsScreen),
            matching: find.byType(Scrollable),
          )
          .first;
      await tester.scrollUntilVisible(
        find.byKey(const Key('settings_offline_ai_card')),
        200,
        scrollable: settingsScroll,
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('settings_offline_ai_card')), findsOneWidget);
      expect(
        find.byKey(const Key('settings_offline_ai_download_button')),
        findsOneWidget,
      );

      backend.gate = Completer<void>();
      await tester.tap(
        find.byKey(const Key('settings_offline_ai_download_button')),
      );
      await tester.pumpAndSettle();
      expect(backend.downloadCalls, 1);
      expect(
        find.byKey(const Key('settings_offline_ai_progress')),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('settings_offline_ai_pause_button')),
        findsOneWidget,
      );

      await tester.tap(
        find.byKey(const Key('settings_offline_ai_pause_button')),
      );
      await tester.pumpAndSettle();
      expect(backend.pauseCalls, 1);
      expect(
        find.byKey(const Key('settings_offline_ai_continue_button')),
        findsOneWidget,
      );

      await tester.tap(
        find.byKey(const Key('settings_offline_ai_continue_button')),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(backend.downloadCalls, 2);
      expect(
        find.byKey(const Key('settings_offline_ai_download_button')),
        findsNothing,
      );
      expect(
        find.byKey(const Key('settings_offline_ai_pause_button')),
        findsNothing,
      );
      expect(
        find.byKey(const Key('settings_offline_ai_continue_button')),
        findsNothing,
      );
      expect(
        find.byKey(const Key('settings_offline_ai_retry_button')),
        findsNothing,
      );
      expect(find.text('Ready'), findsOneWidget);
    },
  );

  testWidgets('Settings offline AI card shows Retry after failure', (
    tester,
  ) async {
    final backend = _FakeVoiceBackend()..failOnce = true;
    await _pumpSettings(tester, backend: backend);

    final settingsScroll = find
        .descendant(
          of: find.byType(SettingsScreen),
          matching: find.byType(Scrollable),
        )
        .first;
    await tester.scrollUntilVisible(
      find.byKey(const Key('settings_offline_ai_card')),
      200,
      scrollable: settingsScroll,
    );
    await tester.pumpAndSettle();
    await tester.tap(
      find.byKey(const Key('settings_offline_ai_download_button')),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.byKey(const Key('settings_offline_ai_error')), findsOneWidget);
    expect(
      find.byKey(const Key('settings_offline_ai_retry_button')),
      findsOneWidget,
    );

    await tester.tap(find.byKey(const Key('settings_offline_ai_retry_button')));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(backend.downloadCalls, 2);
    expect(
      find.byKey(const Key('settings_offline_ai_retry_button')),
      findsNothing,
    );
    expect(find.text('Ready'), findsOneWidget);
  });
}

import 'package:appwrite/models.dart' as models;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:taung_thu_meit_swe/core/i18n/locale_controller.dart';
import 'package:taung_thu_meit_swe/core/services/ai/disease_detector.dart';
import 'package:taung_thu_meit_swe/core/services/auth/session_provider.dart';
import 'package:taung_thu_meit_swe/core/services/database/app_database.dart';
import 'package:taung_thu_meit_swe/core/services/disease/scan_history.dart';
import 'package:taung_thu_meit_swe/core/services/recovery/recovery_code_provider.dart';
import 'package:taung_thu_meit_swe/core/services/recovery/recovery_code_service.dart';
import 'package:taung_thu_meit_swe/core/services/sync/farmer_cloud_sync_service.dart';
import 'package:taung_thu_meit_swe/core/services/sync/sync_hooks.dart';
import 'package:taung_thu_meit_swe/core/services/sync/sync_provider.dart';
import 'package:taung_thu_meit_swe/core/theme/app_theme.dart';
import 'package:taung_thu_meit_swe/features/market/market_repository.dart';
import 'package:taung_thu_meit_swe/features/observations/observations_controller.dart';
import 'package:taung_thu_meit_swe/features/settings/settings_screen.dart';
import 'package:taung_thu_meit_swe/l10n/app_localizations.dart';

class _FakeRecoveryCodeService implements RecoveryCodeService {
  _FakeRecoveryCodeService({required this.userCodes, required this.codeUsers});

  final Map<String, String> userCodes;
  final Map<String, String> codeUsers;
  final List<String> codeRequests = [];
  final List<String> restoreRequests = [];

  @override
  Future<String> getOrCreateRecoveryCode(String userId) async {
    codeRequests.add(userId);
    return userCodes[userId] ?? 'AAAAAA';
  }

  @override
  Future<String?> restoreUserIdFromCode(String code) async {
    restoreRequests.add(code);
    return codeUsers[code];
  }
}

class _RecordingCloudSyncService implements FarmerCloudSyncService {
  final List<String> profileSyncs = [];
  final List<String> restores = [];
  bool failProfile = false;
  bool failRestore = false;

  @override
  Future<void> syncProfile(String userId) async {
    if (failProfile) throw StateError('Simulated offline profile sync');
    profileSyncs.add(userId);
  }

  @override
  Future<int> syncNow(String userId) async => 0;

  @override
  Future<int> pullObservations(String userId) async => 0;

  @override
  Future<bool> restoreFromCloud(String userId) async {
    restores.add(userId);
    if (failRestore) {
      throw StateError('Simulated offline cloud restore');
    }
    return true;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _EmptyScanHistory extends ScanHistory {
  const _EmptyScanHistory();

  @override
  Future<int> pendingCount(String userId) async => 0;
}

class _Counts {
  int observations = 0;
  int localScans = 0;
  int cloudScans = 0;
  int listings = 0;
}

class _ProviderProbe extends ConsumerWidget {
  const _ProviderProbe();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.watch(userObservationsStreamProvider);
    ref.watch(localScansProvider);
    ref.watch(cloudScansProvider);
    ref.watch(listingsProvider);
    return const SizedBox.shrink();
  }
}

Future<void> _pumpSettings(
  WidgetTester tester, {
  required SharedPreferences prefs,
  required _FakeRecoveryCodeService recovery,
  required _RecordingCloudSyncService cloudSync,
  required _Counts counts,
}) async {
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        recoveryCodeServiceProvider.overrideWithValue(recovery),
        farmerCloudSyncServiceProvider.overrideWithValue(cloudSync),
        scanHistoryProvider.overrideWithValue(const _EmptyScanHistory()),
        userObservationsStreamProvider.overrideWith((ref) {
          counts.observations++;
          return Stream<List<Observation>>.value(const <Observation>[]);
        }),
        localScansProvider.overrideWith((ref) async {
          counts.localScans++;
          return const <ScanRecord>[];
        }),
        cloudScansProvider.overrideWith((ref) async {
          counts.cloudScans++;
          return const <DiseaseDetection>[];
        }),
        listingsProvider.overrideWith((ref) async {
          counts.listings++;
          return const <models.Row>[];
        }),
      ],
      child: MaterialApp(
        locale: const Locale('en'),
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        theme: AppTheme.light(languageCode: 'en'),
        home: const Stack(
          children: [
            Positioned.fill(child: SettingsScreen()),
            _ProviderProbe(),
          ],
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  setUp(() {
    PackageInfo.setMockInitialValues(
      appName: 'Taung Thu Meit Swe',
      packageName: 'taung_thu_meit_swe',
      version: '1.0.0',
      buildNumber: '1',
      buildSignature: '',
    );
  });

  testWidgets(
    'restore switches identity, restores cloud data and invalidates providers',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(360, 800));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      SharedPreferences.setMockInitialValues({
        'app_locale_code': 'en',
        'appwrite_user_id': 'farmer-a',
      });
      final prefs = await SharedPreferences.getInstance();
      final recovery = _FakeRecoveryCodeService(
        userCodes: const {'farmer-a': 'AAA111', 'farmer-b': 'BBB222'},
        codeUsers: const {'XYZ789': 'farmer-b'},
      );
      final cloudSync = _RecordingCloudSyncService();
      final counts = _Counts();

      await _pumpSettings(
        tester,
        prefs: prefs,
        recovery: recovery,
        cloudSync: cloudSync,
        counts: counts,
      );

      // Opening Settings syncs the current profile and shows its code.
      expect(cloudSync.profileSyncs, ['farmer-a']);
      expect(find.text('AAA111'), findsOneWidget);
      expect(counts.observations, 1);
      expect(counts.localScans, 1);
      expect(counts.cloudScans, 1);
      expect(counts.listings, 1);

      final container = ProviderScope.containerOf(
        tester.element(find.byType(SettingsScreen)),
      );
      expect(container.read(currentUserIdProvider), 'farmer-a');

      // A short code is rejected locally without hitting the service.
      await tester.enterText(
        find.byKey(const Key('restore_code_input')),
        'ABC',
      );
      await tester.tap(find.byKey(const Key('restore_code_button')));
      await tester.pumpAndSettle();
      expect(find.text('Code not found.'), findsOneWidget);
      expect(recovery.restoreRequests, isEmpty);
      expect(container.read(currentUserIdProvider), 'farmer-a');

      // A 6-char unknown code shows not-found feedback and keeps the user.
      await tester.enterText(
        find.byKey(const Key('restore_code_input')),
        'ZZZ999',
      );
      await tester.tap(find.byKey(const Key('restore_code_button')));
      await tester.pumpAndSettle();
      expect(recovery.restoreRequests, ['ZZZ999']);
      expect(find.text('Code not found.'), findsOneWidget);
      expect(container.read(currentUserIdProvider), 'farmer-a');
      expect(cloudSync.restores, isEmpty);

      // Lowercase input is normalized, then identity and cloud data restore.
      await tester.enterText(
        find.byKey(const Key('restore_code_input')),
        'xyz789',
      );
      await tester.tap(find.byKey(const Key('restore_code_button')));
      await tester.pumpAndSettle();

      expect(recovery.restoreRequests, ['ZZZ999', 'XYZ789']);
      expect(container.read(currentUserIdProvider), 'farmer-b');
      expect(prefs.getString(kUserIdPrefsKey), 'farmer-b');
      expect(cloudSync.restores, ['farmer-b']);
      expect(find.text('Restored.'), findsOneWidget);
      expect(find.text('BBB222'), findsOneWidget);
      expect(find.text('AAA111'), findsNothing);
      expect(counts.observations, 2);
      expect(counts.localScans, 2);
      expect(counts.cloudScans, 2);
      expect(counts.listings, 2);
      final input = tester.widget<TextField>(
        find.byKey(const Key('restore_code_input')),
      );
      expect(input.controller!.text, isEmpty);
      expect(tester.takeException(), isNull);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
    },
  );

  testWidgets('settings shows pending offline work and manual sync clears it', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(360, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    SharedPreferences.setMockInitialValues({
      'app_locale_code': 'en',
      'appwrite_user_id': 'farmer-a',
      kProfileSyncDirtyPrefsKey: true,
    });
    final prefs = await SharedPreferences.getInstance();
    final recovery = _FakeRecoveryCodeService(
      userCodes: const {'farmer-a': 'AAA111'},
      codeUsers: const {},
    );
    final cloudSync = _RecordingCloudSyncService()..failProfile = true;
    final counts = _Counts();

    await _pumpSettings(
      tester,
      prefs: prefs,
      recovery: recovery,
      cloudSync: cloudSync,
      counts: counts,
    );

    expect(isProfileSyncDirty(prefs), isTrue);
    expect(find.text('1 offline'), findsOneWidget);
    expect(find.byKey(const Key('sync_now_button')), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.tap(find.byKey(const Key('sync_now_button')));
    await tester.pumpAndSettle();

    expect(isProfileSyncDirty(prefs), isFalse);
    expect(find.text('1 offline'), findsNothing);
    expect(find.text('Synced'), findsOneWidget);
    expect(find.text('Synced 0 note(s).'), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });

  testWidgets('restore switches identity even when cloud restore fails', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(360, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    SharedPreferences.setMockInitialValues({
      'app_locale_code': 'en',
      'appwrite_user_id': 'farmer-a',
    });
    final prefs = await SharedPreferences.getInstance();
    final recovery = _FakeRecoveryCodeService(
      userCodes: const {'farmer-a': 'AAA111', 'farmer-b': 'BBB222'},
      codeUsers: const {'XYZ789': 'farmer-b'},
    );
    final cloudSync = _RecordingCloudSyncService()..failRestore = true;
    final counts = _Counts();

    await _pumpSettings(
      tester,
      prefs: prefs,
      recovery: recovery,
      cloudSync: cloudSync,
      counts: counts,
    );

    final container = ProviderScope.containerOf(
      tester.element(find.byType(SettingsScreen)),
    );

    await tester.enterText(
      find.byKey(const Key('restore_code_input')),
      'XYZ789',
    );
    await tester.tap(find.byKey(const Key('restore_code_button')));
    await tester.pumpAndSettle();

    expect(container.read(currentUserIdProvider), 'farmer-b');
    expect(cloudSync.restores, ['farmer-b']);
    expect(find.text('Restored.'), findsOneWidget);
    expect(find.text('BBB222'), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });
}

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:taung_thu_meit_swe/l10n/app_localizations.dart';

import 'core/i18n/locale_controller.dart';
import 'core/routing/app_router.dart';
import 'core/services/auth/auth_providers.dart';
import 'core/services/disease/scan_session_controller.dart';
import 'core/services/sync/sync_provider.dart';
import 'core/theme/app_theme.dart';
import 'core/theme/theme_controller.dart';

/// Root messenger used by app-level completion notifications.
final GlobalKey<ScaffoldMessengerState> appScaffoldMessengerKey =
    GlobalKey<ScaffoldMessengerState>(debugLabel: 'app_scaffold_messenger');

class TaungThuMeitSweApp extends ConsumerStatefulWidget {
  const TaungThuMeitSweApp({super.key});

  @override
  ConsumerState<TaungThuMeitSweApp> createState() => _TaungThuMeitSweAppState();
}

class _TaungThuMeitSweAppState extends ConsumerState<TaungThuMeitSweApp>
    with WidgetsBindingObserver {
  AppLifecycleState _lifecycleState = AppLifecycleState.resumed;
  ScanSessionState? _pendingScanNotice;
  bool _scanNoticeScheduled = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _lifecycleState =
        WidgetsBinding.instance.lifecycleState ?? AppLifecycleState.resumed;
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _lifecycleState = state;
    if (state != AppLifecycleState.resumed) return;
    try {
      ref.read(syncCoordinatorProvider).onResume();
    } catch (_) {}
    _maybeShowScanNotice();
  }

  void _maybeShowScanNotice() {
    final notice = _pendingScanNotice;
    if (notice == null || _lifecycleState != AppLifecycleState.resumed) return;
    final router = ref.read(appRouterProvider);
    final path = router.state.matchedLocation;
    if (path == '/disease') {
      _pendingScanNotice = null;
      return;
    }
    final messenger = appScaffoldMessengerKey.currentState;
    if (messenger == null) {
      if (_scanNoticeScheduled) return;
      _scanNoticeScheduled = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _scanNoticeScheduled = false;
        if (mounted) _maybeShowScanNotice();
      });
      return;
    }
    _pendingScanNotice = null;
    final my = ref.read(localeControllerProvider).languageCode == 'my';
    messenger.hideCurrentSnackBar();
    messenger.showSnackBar(
      SnackBar(
        key: const Key('scan_completion_snackbar'),
        duration: const Duration(seconds: 6),
        content: Text(
          scanCompletionMessage(notice, my: my),
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
        ),
        action: SnackBarAction(
          label: my ? 'ကြည့်ရန်' : 'View',
          onPressed: () {
            final current = ref.read(appRouterProvider);
            if (current.state.matchedLocation != '/disease') {
              current.pushNamed('disease');
            }
          },
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    // Initialize the local farmer identity once per app launch.
    // Results propagate to currentUserIdProvider → downstream rebuilds.
    ref.watch(farmerIdentityBootstrapProvider);
    // Keep the sync coordinator attached to local save events. Automatic
    // syncing only starts once the bootstrap marks it started.
    ref.watch(syncCoordinatorProvider);
    // Best-effort cloud registration/sync after identity is ready.
    ref.listen(farmerCloudBootstrapProvider, (_, _) {});
    // App-level scan completion notification. A transition from running to
    // completed/failed earns one SnackBar with a View action, deferred while
    // the app is backgrounded so it is not missed.
    ref.listen<ScanSessionState>(scanSessionControllerProvider, (
      previous,
      next,
    ) {
      if (previous == null || !previous.isRunning) return;
      if (!next.isCompleted && !next.isFailed) return;
      _pendingScanNotice = next;
      _maybeShowScanNotice();
    });

    final locale = ref.watch(localeControllerProvider);
    final themeMode = ref.watch(themeModeControllerProvider);
    final router = ref.watch(appRouterProvider);

    return MaterialApp.router(
      scaffoldMessengerKey: appScaffoldMessengerKey,
      debugShowCheckedModeBanner: false,
      onGenerateTitle: (context) => AppLocalizations.of(context)!.appTitle,
      locale: locale,
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      theme: AppTheme.light(languageCode: locale.languageCode),
      darkTheme: AppTheme.dark(languageCode: locale.languageCode),
      themeMode: themeMode,
      themeAnimationDuration: const Duration(milliseconds: 260),
      themeAnimationCurve: Curves.easeOutCubic,
      routerConfig: router,
    );
  }
}

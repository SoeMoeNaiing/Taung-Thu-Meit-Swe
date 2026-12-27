import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:taung_thu_meit_swe/l10n/app_localizations.dart';

import 'core/i18n/locale_controller.dart';
import 'core/routing/app_router.dart';
import 'core/services/auth/auth_providers.dart';
import 'core/services/sync/sync_provider.dart';
import 'core/theme/app_theme.dart';
import 'core/theme/theme_controller.dart';

class TaungThuMeitSweApp extends ConsumerStatefulWidget {
  const TaungThuMeitSweApp({super.key});

  @override
  ConsumerState<TaungThuMeitSweApp> createState() => _TaungThuMeitSweAppState();
}

class _TaungThuMeitSweAppState extends ConsumerState<TaungThuMeitSweApp>
    with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) return;
    try {
      ref.read(syncCoordinatorProvider).onResume();
    } catch (_) {}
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

    final locale = ref.watch(localeControllerProvider);
    final themeMode = ref.watch(themeModeControllerProvider);
    final router = ref.watch(appRouterProvider);

    return MaterialApp.router(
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

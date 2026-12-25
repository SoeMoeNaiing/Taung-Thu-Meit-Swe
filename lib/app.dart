import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:taung_thu_meit_swe/l10n/app_localizations.dart';

import 'core/i18n/locale_controller.dart';
import 'core/routing/app_router.dart';
import 'core/services/auth/auth_providers.dart';
import 'core/services/sync/sync_provider.dart';
import 'core/theme/app_theme.dart';

class TaungThuMeitSweApp extends ConsumerWidget {
  const TaungThuMeitSweApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Initialize the local farmer identity once per app launch.
    // Results propagate to currentUserIdProvider → downstream rebuilds.
    ref.watch(farmerIdentityBootstrapProvider);
    // Best-effort cloud registration/sync after identity is ready.
    ref.listen(farmerCloudBootstrapProvider, (_, _) {});

    final locale = ref.watch(localeControllerProvider);
    final router = ref.watch(appRouterProvider);

    return MaterialApp.router(
      debugShowCheckedModeBanner: false,
      onGenerateTitle: (context) => AppLocalizations.of(context)!.appTitle,
      locale: locale,
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      theme: AppTheme.light(languageCode: locale.languageCode),
      routerConfig: router,
    );
  }
}

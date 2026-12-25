import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:taung_thu_meit_swe/l10n/app_localizations.dart';

import '../../core/i18n/l10n_ext.dart';
import '../../core/i18n/locale_controller.dart';
import '../../core/services/auth/session_provider.dart';
import '../../core/services/disease/scan_history.dart';
import '../../core/services/location/location_provider.dart';
import '../../core/services/recovery/recovery_code_provider.dart';
import '../../core/services/sync/pending_sync_provider.dart';
import '../../core/services/sync/sync_hooks.dart';
import '../../core/services/sync/sync_provider.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/farm_ui_kit.dart';
import '../market/market_repository.dart';
import '../observations/observations_controller.dart';

/// Dedicated settings screen: recovery code, sync, location, language and
/// app version live here instead of inside the Records tab.
class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key});

  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen> {
  final _restoreController = TextEditingController();
  String? _restoreFeedback;
  bool _restoreSuccess = false;
  bool _restoring = false;
  bool _locationGranted = false;

  late final Future<PackageInfo?> _packageInfo = PackageInfo.fromPlatform()
      .then<PackageInfo?>((info) => info, onError: (_) => null);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      unawaited(_syncProfileQuietly());
    });
  }

  @override
  void dispose() {
    _restoreController.dispose();
    super.dispose();
  }

  /// Uploads the latest location/phone/locale/code when Settings opens so the
  /// code shown here can restore this farmer on another phone. Failures are
  /// ignored because the app stays usable offline.
  Future<void> _syncProfileQuietly() async {
    final userId = ref.read(currentUserIdProvider);
    if (userId.isEmpty || userId == kFallbackGuestUserId) return;
    final prefs = ref.read(sharedPreferencesProvider);
    try {
      await ref.read(farmerCloudSyncServiceProvider).syncProfile(userId);
      await setProfileSyncDirty(prefs, false);
      if (mounted) {
        try {
          ref.read(syncRevisionProvider.notifier).bump();
        } catch (_) {}
      }
    } catch (_) {
      // Best-effort profile sync; never block Settings on connectivity.
    }
  }

  Future<void> _copyCode(String code, AppLocalizations l10n) async {
    await Clipboard.setData(ClipboardData(text: code));
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(l10n.codeCopiedMessage)));
  }

  Future<void> _handleRestore(AppLocalizations l10n) async {
    if (_restoring) return;
    final code = _restoreController.text.trim().toUpperCase();
    if (code.length != 6) {
      setState(() {
        _restoreSuccess = false;
        _restoreFeedback = l10n.restoreCodeNotFound;
      });
      return;
    }

    setState(() => _restoring = true);
    try {
      final service = ref.read(recoveryCodeServiceProvider);
      final userId = await service.restoreUserIdFromCode(code);
      if (userId == null || userId.isEmpty) {
        throw StateError('Recovery code not found.');
      }
      await ref.read(currentUserIdProvider.notifier).setUserId(userId);
      try {
        await ref.read(farmerCloudSyncServiceProvider).restoreFromCloud(userId);
      } catch (_) {
        // Offline restore still switches identity using the cached mapping.
      }
      if (!mounted) return;
      ref.invalidate(currentRecoveryCodeProvider);
      ref.invalidate(userObservationsStreamProvider);
      ref.invalidate(localScansProvider);
      ref.invalidate(cloudScansProvider);
      ref.invalidate(listingsProvider);
      setState(() {
        _restoring = false;
        _restoreSuccess = true;
        _restoreFeedback = l10n.restoreCodeSuccess;
      });
      _restoreController.clear();
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _restoring = false;
        _restoreSuccess = false;
        _restoreFeedback = l10n.restoreCodeNotFound;
      });
    }
  }

  Future<void> _syncNow(AppLocalizations l10n) async {
    final synced = await ref
        .read(syncActionControllerProvider.notifier)
        .syncNow();
    if (!mounted) return;
    final hasError = ref.read(syncActionControllerProvider).hasError;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          hasError ? l10n.syncFailedMessage : l10n.syncCompletedMessage(synced),
        ),
      ),
    );
  }

  Future<void> _requestLocationPermission() async {
    final status = await Permission.locationWhenInUse.request();
    if (!mounted) return;
    setState(() => _locationGranted = status.isGranted);
  }

  Future<void> _changeLocation() async {
    await ref.read(farmLocationControllerProvider.notifier).reopenSetup();
    if (!mounted) return;
    Navigator.of(context).maybePop();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final colors = context.appColors;
    final codeAsync = ref.watch(currentRecoveryCodeProvider);
    final syncState = ref.watch(syncActionControllerProvider);
    final locale = ref.watch(localeControllerProvider);
    final observationsAsync = ref.watch(userObservationsStreamProvider);
    final extraPendingAsync = ref.watch(extraPendingSyncCountProvider);
    final pendingNotes =
        observationsAsync.value?.where((o) => o.remoteId == null).length ?? 0;
    final pendingTotal = pendingNotes + (extraPendingAsync.value ?? 0);

    return Scaffold(
      appBar: AppBar(title: Text(l10n.settingsTitle)),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
        children: [
          _buildRecoveryCard(context, l10n, colors, codeAsync),
          const SizedBox(height: 14),
          _buildSyncCard(context, l10n, colors, syncState, pendingTotal),
          const SizedBox(height: 14),
          _buildLocationCard(context, l10n, colors),
          const SizedBox(height: 14),
          _buildLanguageCard(context, l10n, colors, locale),
          const SizedBox(height: 14),
          _buildAboutCard(context, l10n, colors),
        ],
      ),
    );
  }

  Widget _buildRecoveryCard(
    BuildContext context,
    AppLocalizations l10n,
    AppColors colors,
    AsyncValue<String> codeAsync,
  ) {
    return FarmCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          FarmSectionHeader(
            icon: Icons.key_rounded,
            title: l10n.recoverySectionTitle,
          ),
          const SizedBox(height: 10),
          Text(
            l10n.settingsRecoveryHelp,
            style: Theme.of(context).textTheme.bodySmall
                ?.copyWith(color: colors.textMuted),
          ),
          const SizedBox(height: 12),
          codeAsync.when(
            data: (code) => Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              decoration: BoxDecoration(
                color: colors.leafMist50,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: colors.borderSubtle),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          l10n.recoveryCodeLabel,
                          style: Theme.of(context).textTheme.labelMedium
                              ?.copyWith(
                                color: colors.textMuted,
                                fontWeight: FontWeight.w500,
                              ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          code,
                          key: const Key('recovery_code_value'),
                          style: Theme.of(context).textTheme.titleLarge
                              ?.copyWith(
                                color: colors.brandPrimary,
                                fontWeight: FontWeight.w700,
                                letterSpacing: 3,
                              ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  FilledButton.tonalIcon(
                    onPressed: () => _copyCode(code, l10n),
                    icon: const Icon(Icons.copy, size: 16),
                    label: Text(l10n.copyCodeButton),
                  ),
                ],
              ),
            ),
            loading: () => const LinearProgressIndicator(minHeight: 3),
            error: (_, _) => const SizedBox.shrink(),
          ),
          const SizedBox(height: 18),
          Text(
            l10n.settingsRestoreHelp,
            style: Theme.of(context).textTheme.bodySmall
                ?.copyWith(color: colors.textMuted),
          ),
          const SizedBox(height: 8),
          TextField(
            key: const Key('restore_code_input'),
            controller: _restoreController,
            textCapitalization: TextCapitalization.characters,
            maxLength: 6,
            decoration: InputDecoration(
              labelText: l10n.restoreCodeHint,
              counterText: '',
            ),
          ),
          const SizedBox(height: 10),
          FarmActionButton(
            buttonKey: const Key('restore_code_button'),
            label: l10n.restoreCodeButton,
            icon: Icons.restore_rounded,
            height: 50,
            onPressed: _restoring ? null : () => _handleRestore(l10n),
          ),
          if (_restoreFeedback != null) ...[
            const SizedBox(height: 8),
            Text(
              _restoreFeedback!,
              style: TextStyle(
                color: _restoreSuccess
                    ? colors.brandPrimary
                    : colors.accentHarvest,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildSyncCard(
    BuildContext context,
    AppLocalizations l10n,
    AppColors colors,
    AsyncValue<int?> syncState,
    int pendingTotal,
  ) {
    final hasPending = pendingTotal > 0;
    return FarmCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          FarmSectionHeader(
            icon: Icons.cloud_sync_outlined,
            title: l10n.settingsSyncTitle,
            trailing: FarmPill(
              label: hasPending
                  ? l10n.syncStatusPending(pendingTotal)
                  : l10n.syncStatusSynced,
              icon: hasPending
                  ? Icons.cloud_off_outlined
                  : Icons.cloud_done_outlined,
              foreground: hasPending
                  ? colors.accentHarvest
                  : colors.brandPrimary,
              background: hasPending
                  ? colors.accentHarvestTint
                  : colors.brandTint,
            ),
          ),
          const SizedBox(height: 10),
          Text(
            context.tr(
              'Saved on this device first and synced automatically when online.',
              'ဤစက်တွင် ဦးစွာသိမ်းပြီး အင်တာနက်ရသောအခါ အလိုအလျောက် ချိတ်ဆက်ပါမည်။',
            ),
            key: const Key('settings_sync_status_text'),
            style: Theme.of(context).textTheme.bodySmall
                ?.copyWith(color: colors.textMuted),
          ),
          const SizedBox(height: 12),
          FarmActionButton(
            buttonKey: const Key('sync_now_button'),
            label: l10n.syncNowButton,
            icon: Icons.sync,
            variant: FarmButtonVariant.outline,
            height: 50,
            onPressed: syncState.isLoading ? null : () => _syncNow(l10n),
          ),
        ],
      ),
    );
  }

  Widget _buildLocationCard(
    BuildContext context,
    AppLocalizations l10n,
    AppColors colors,
  ) {
    return FarmCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          FarmSectionHeader(
            icon: Icons.my_location_rounded,
            title: l10n.settingsLocationTitle,
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Icon(
                _locationGranted
                    ? Icons.gps_fixed
                    : Icons.location_searching_rounded,
                size: 18,
                color: _locationGranted
                    ? colors.brandPrimary
                    : colors.accentInfo,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  _locationGranted
                      ? l10n.locationGrantedLabel
                      : l10n.locationNeededLabel,
                  style: Theme.of(context).textTheme.bodySmall
                      ?.copyWith(color: colors.textMuted),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          FarmActionButton(
            label: l10n.checkLocationPermission,
            icon: Icons.gps_not_fixed_rounded,
            variant: FarmButtonVariant.outline,
            height: 50,
            onPressed: _requestLocationPermission,
          ),
          const SizedBox(height: 8),
          FarmActionButton(
            buttonKey: const Key('change_location_button'),
            label: l10n.changeLocationButton,
            icon: Icons.edit_location_alt_outlined,
            variant: FarmButtonVariant.soft,
            height: 48,
            onPressed: _changeLocation,
          ),
        ],
      ),
    );
  }

  Widget _buildLanguageCard(
    BuildContext context,
    AppLocalizations l10n,
    AppColors colors,
    Locale locale,
  ) {
    final currentLanguage = locale.languageCode == 'my'
        ? context.tr('Burmese', 'မြန်မာ')
        : context.tr('English', 'English');
    return FarmCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          FarmSectionHeader(
            icon: Icons.translate_rounded,
            title: l10n.settingsLanguageTitle,
            trailing: FarmPill(
              label: currentLanguage,
              foreground: colors.brandPrimary,
              background: colors.brandTint,
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: Text(
                  l10n.settingsChangeLanguage,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: colors.textMuted,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              FarmLanguageToggle(
                key: const Key('settings_locale_toggle'),
                localeCode: locale.languageCode,
                height: 48,
                onChanged: (code) => ref
                    .read(localeControllerProvider.notifier)
                    .setLocale(Locale(code)),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildAboutCard(
    BuildContext context,
    AppLocalizations l10n,
    AppColors colors,
  ) {
    return FarmCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          FarmSectionHeader(
            icon: Icons.info_outline_rounded,
            title: l10n.settingsAboutTitle,
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Image.asset('assets/farmer.png', width: 40, height: 40),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      l10n.appTitle,
                      style: Theme.of(context).textTheme.titleSmall?.copyWith(
                        color: colors.textMain,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      l10n.settingsAboutSubtitle,
                      style: Theme.of(context).textTheme.bodySmall
                          ?.copyWith(color: colors.textMuted),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          FutureBuilder<PackageInfo?>(
            future: _packageInfo,
            builder: (context, snapshot) {
              final info = snapshot.data;
              if (info == null) return const SizedBox.shrink();
              return Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 10,
                ),
                decoration: BoxDecoration(
                  color: colors.leafSurfaceAlt,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: colors.borderSubtle),
                ),
                child: Row(
                  children: [
                    Icon(
                      Icons.verified_outlined,
                      size: 18,
                      color: colors.brandPrimary,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        l10n.settingsVersionLabel(
                          info.version,
                          info.buildNumber,
                        ),
                        key: const Key('app_version_text'),
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: colors.textMain,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
        ],
      ),
    );
  }
}
